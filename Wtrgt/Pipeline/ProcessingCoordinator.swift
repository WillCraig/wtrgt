import ActivityKit
import BackgroundTasks
import Foundation
import os
import SwiftData
import WtrgtCore
import WtrgtKit

/// Keeps a long read alive with a Live Activity and, when the system accepts
/// it, a continued-processing task. A processing task is the backup if the
/// app is killed before the video finishes. Not compiled here.
private struct ActivityBox: @unchecked Sendable {
    let value: Activity<ProcessingActivityAttributes>
}

@MainActor
final class ProcessingCoordinator {
    static let shared = ProcessingCoordinator()

    private var container: ModelContainer?
    private var inFlight: [UUID: Task<Bool, Never>] = [:]
    private var activityTracker = ProcessingActivityTracker<ActivityBox>()
    private var continuedProgressSink: ((Double, String) -> Void)?
    private var lastActivityUpdate: [UUID: Date] = [:]
    private var didRegisterContinued = false
    private var didRegisterFinish = false
    private let logger = Logger(subsystem: "com.willcraig.wtrgt", category: "processing")

    private init() {}

    func configure(_ container: ModelContainer) {
        self.container = container
        registerBackgroundTasks()
        let preserved = WtrgtLaunch.peekPendingVideo().map { Set([$0]) } ?? []
        Task.detached(priority: .utility) {
            TemporaryRecordingCleanup.sweepOrphanedRecordings(preserving: preserved)
        }
        Task { await resumeUnfinished() }
    }

    func registerBackgroundTasks() {
        registerContinuedIfNeeded()
        registerFinishIfNeeded()
    }

    func importVideo(at url: URL, source: String) {
        guard let context = container?.mainContext else { return }
        let id = UUID()
        let record = ScanRecord(
            id: id,
            title: "Reading…",
            sourceRaw: source,
            statusRaw: ScanStatus.processing.rawValue
        )
        context.insert(record)
        try? context.save()
        SpotlightIndexer.index(record)
        Task {
            do {
                _ = try await Task.detached {
                    defer { TemporaryRecordingCleanup.removeIfManagedVideo(url) }
                    return try ScanFiles.copyVideo(from: url, id: id)
                }.value
                record.videoFileName = "video.mov"
                try? context.save()
                self.submitContinued(title: record.title)
                self.scheduleFinish()
                await self.run(id: id)
            } catch {
                record.statusRaw = ScanStatus.failed.rawValue
                record.failureMessage = error.localizedDescription
                try? context.save()
                Haptics.warning()
            }
        }
    }

    @discardableResult
    func run(id: UUID) async -> Bool {
        if let existing = inFlight[id] {
            return await existing.value
        }
        let task = Task { await self.work(id: id) }
        inFlight[id] = task
        let completed = await task.value
        inFlight[id] = nil
        return completed
    }

    private func work(id: UUID) async -> Bool {
        guard let context = container?.mainContext else { return true }
        let identifier = id
        let descriptor = FetchDescriptor<ScanRecord>(predicate: #Predicate { $0.id == identifier })
        guard let record = try? context.fetch(descriptor).first else { return true }
        guard record.status == .processing else { return true }
        guard let video = try? ScanFiles.file("video.mov", id: id),
              FileManager.default.fileExists(atPath: video.path) else {
            record.statusRaw = ScanStatus.failed.rawValue
            record.failureMessage = "The video is no longer on this device."
            try? context.save()
            return true
        }

        await startActivity(id: id, title: record.title)
        if Task.isCancelled {
            await endActivity(id: id, line: "Paused", finalFraction: nil)
            return false
        }
        let checkpointURL = try? ScanFiles.file("checkpoint.json", id: id)
        let checkpoint = checkpointURL.flatMap { url -> ScanCheckpoint? in
            guard let data = try? Data(contentsOf: url) else { return nil }
            return try? JSONDecoder().decode(ScanCheckpoint.self, from: data)
        }
        let cleanup = UserDefaults.standard.object(forKey: ModelSettings.cleanup) as? Bool ?? true
        let summarize = UserDefaults.standard.object(forKey: ModelSettings.summary) as? Bool ?? true

        do {
            let draft = try await ScanWork.process(
                url: video,
                cleanup: cleanup,
                summarize: summarize,
                checkpoint: checkpoint,
                checkpointURL: checkpointURL
            ) { [weak self] fraction, line in
                Task { @MainActor in
                    self?.report(id: id, fraction: fraction, line: line)
                }
            }
            if Task.isCancelled {
                await endActivity(id: id, line: "Paused", finalFraction: nil)
                return false
            }
            record.title = draft.title
            record.plainText = draft.plainText
            record.summaryText = draft.summary
            record.averageConfidence = draft.averageConfidence
            record.durationSeconds = draft.duration
            record.cleanedWithFoundationModel = draft.cleanedWithModel
            record.statusRaw = ScanStatus.ready.rawValue
            record.failureMessage = nil
            if let jpeg = draft.thumbnailJPEG, let thumb = try? ScanFiles.file("thumbnail.jpg", id: id) {
                try? jpeg.write(to: thumb, options: .atomic)
                record.thumbnailFileName = "thumbnail.jpg"
            }
            if let checkpointURL {
                try? FileManager.default.removeItem(at: checkpointURL)
            }
            try? context.save()
            SpotlightIndexer.index(record)
            await endActivity(id: id, line: "Text is ready", finalFraction: 1)
            Haptics.success()
            return true
        } catch is CancellationError {
            await endActivity(id: id, line: "Paused", finalFraction: nil)
            return false
        } catch {
            record.statusRaw = ScanStatus.failed.rawValue
            record.failureMessage = error.localizedDescription
            try? context.save()
            await endActivity(id: id, line: "Could not read the video", finalFraction: nil)
            Haptics.warning()
            return true
        }
    }

    private func report(id: UUID, fraction: Double, line: String) {
        continuedProgressSink?(fraction, line)
        guard let box = activityTracker.recordProgress(fraction, for: id) else { return }
        let now = Date()
        if fraction < 0.999, let last = lastActivityUpdate[id], now.timeIntervalSince(last) < 0.4 {
            return
        }
        lastActivityUpdate[id] = now
        let state = ProcessingActivityAttributes.ContentState(fraction: fraction, statusLine: line)
        Task {
            await box.value.update(ActivityContent(state: state, staleDate: nil))
        }
    }

    private func startActivity(id: UUID, title: String) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let attributes = ProcessingActivityAttributes(title: title, scanID: id.uuidString)
        let state = ProcessingActivityAttributes.ContentState(fraction: 0, statusLine: "Starting")
        guard let activity = try? await Activity.request(
            attributes: attributes,
            content: ActivityContent(state: state, staleDate: nil),
            pushType: nil
        ) else { return }
        activityTracker.start(ActivityBox(value: activity), for: id)
    }

    private func endActivity(id: UUID, line: String, finalFraction: Double?) async {
        guard let ended = activityTracker.end(for: id, finalFraction: finalFraction) else { return }
        lastActivityUpdate[id] = nil
        let state = ProcessingActivityAttributes.ContentState(fraction: ended.fraction, statusLine: line)
        let box = ended.activity
        await Task {
            await box.value.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .immediate)
        }.value
    }

    private func cancelAllInFlight() {
        inFlight.values.forEach { $0.cancel() }
    }

    private func registerContinuedIfNeeded() {
        guard !didRegisterContinued else { return }
        didRegisterContinued = true
        let registered = BGTaskScheduler.shared.register(
            forTaskWithIdentifier: BackgroundTaskPolicy.continuedIdentifier,
            using: nil
        ) { task in
            guard let continued = task as? BGContinuedProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            let box = ContinuedTaskBox(continued)
            box.setFraction(0)
            box.onExpire {
                Task { @MainActor in
                    self.cancelAllInFlight()
                }
            }
            Task { @MainActor in
                self.continuedProgressSink = { fraction, _ in
                    box.setFraction(fraction)
                }
                let completed = await self.resumeUnfinished()
                self.continuedProgressSink = nil
                box.finish(success: completed)
            }
        }
        if !registered {
            logger.error("Failed to register continued background task")
        }
    }

    private func submitContinued(title: String) {
        let request = BGContinuedProcessingTaskRequest(
            identifier: BackgroundTaskPolicy.continuedIdentifier,
            title: "Reading \(title)",
            subtitle: "On this device"
        )
        request.strategy = .fail
        do {
            try BGTaskScheduler.shared.submit(request)
        } catch {
            logger.error("Failed to submit continued background task")
        }
    }

    private func registerFinishIfNeeded() {
        guard !didRegisterFinish else { return }
        didRegisterFinish = true
        let registered = BGTaskScheduler.shared.register(
            forTaskWithIdentifier: BackgroundTaskPolicy.finishScanIdentifier,
            using: nil
        ) { task in
            guard let processing = task as? BGProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            processing.expirationHandler = {
                Task { @MainActor in
                    self.cancelAllInFlight()
                }
            }
            Task { @MainActor in
                let completed = await self.resumeUnfinished()
                processing.setTaskCompleted(success: completed)
            }
        }
        if !registered {
            logger.error("Failed to register finish-scan background task")
        }
    }

    private func scheduleFinish() {
        let request = BGProcessingTaskRequest(identifier: BackgroundTaskPolicy.finishScanIdentifier)
        request.requiresNetworkConnectivity = false
        request.requiresExternalPower = false
        request.earliestBeginDate = Date(timeIntervalSinceNow: 5 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    @discardableResult
    private func resumeUnfinished() async -> Bool {
        guard let context = container?.mainContext else { return true }
        let descriptor = FetchDescriptor<ScanRecord>(
            predicate: #Predicate { $0.statusRaw == "processing" }
        )
        let records = (try? context.fetch(descriptor)) ?? []
        var allCompleted = true
        for record in records {
            let finished = await run(id: record.id)
            if !finished {
                allCompleted = false
                break
            }
        }
        return allCompleted
    }
}

/// Lets a background-task callback update progress from the main actor.
private final class ContinuedTaskBox: @unchecked Sendable {
    private let task: BGContinuedProcessingTask

    init(_ task: BGContinuedProcessingTask) {
        self.task = task
    }

    func setFraction(_ fraction: Double) {
        task.progress.totalUnitCount = 1000
        let completed = (min(1, max(0, fraction)) * 1000).rounded()
        task.progress.completedUnitCount = Int64(completed)
    }

    func finish(success: Bool) {
        task.setTaskCompleted(success: success)
    }

    func onExpire(_ body: @escaping () -> Void) {
        task.expirationHandler = body
    }
}
