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
                let identifier = id
                let descriptor = FetchDescriptor<ScanRecord>(predicate: #Predicate { $0.id == identifier })
                guard let current = try? context.fetch(descriptor).first, !current.isDeleted else {
                    ScanFiles.remove(id: id)
                    return
                }
                current.videoFileName = "video.mov"
                try? context.save()
                self.submitContinued(title: record.title)
                self.scheduleFinish()
                await self.run(id: id)
            } catch {
                let identifier = id
                let descriptor = FetchDescriptor<ScanRecord>(predicate: #Predicate { $0.id == identifier })
                guard let current = try? context.fetch(descriptor).first, !current.isDeleted else { return }
                current.statusRaw = ScanStatus.failed.rawValue
                current.failureMessage = error.localizedDescription
                current.failureRetryable = false
                try? context.save()
                Haptics.warning()
            }
        }
    }

    /// Stops an in-flight read for a scan that is being deleted. Files are
    /// removed by the caller; this only cancels work and ends its activity.
    func cancel(id: UUID) {
        inFlight.removeValue(forKey: id)?.cancel()
        lastActivityUpdate[id] = nil
        Task { await endActivity(id: id, line: "Cancelled", finalFraction: nil) }
    }

    /// Restarts a failed read when the failure is one a retry can fix. The
    /// copied video stays in place on failure, so no source file is needed.
    @discardableResult
    func retry(id: UUID) async -> Bool {
        await restart(id: id, allowingReady: false)
    }

    /// Re-reads a finished scan with the current recognition language setting.
    @discardableResult
    func reprocess(id: UUID) async -> Bool {
        await restart(id: id, allowingReady: true)
    }

    private func restart(id: UUID, allowingReady: Bool) async -> Bool {
        guard let context = container?.mainContext else { return false }
        let identifier = id
        let descriptor = FetchDescriptor<ScanRecord>(predicate: #Predicate { $0.id == identifier })
        guard let record = try? context.fetch(descriptor).first, !record.isDeleted else { return false }
        switch record.status {
        case .failed:
            guard record.canRetry else { return false }
        case .ready:
            guard allowingReady else { return false }
        case .processing:
            return false
        }
        guard let video = ScanFiles.existingFile("video.mov", id: id),
              FileManager.default.fileExists(atPath: video.path) else {
            record.statusRaw = ScanStatus.failed.rawValue
            record.failureMessage = "The video is no longer on this device."
            record.failureRetryable = false
            try? context.save()
            return false
        }
        if let checkpoint = ScanFiles.existingFile("checkpoint.json", id: id) {
            try? FileManager.default.removeItem(at: checkpoint)
        }
        record.statusRaw = ScanStatus.processing.rawValue
        record.failureMessage = nil
        record.failureRetryable = nil
        record.recognitionWarning = nil
        try? context.save()
        SpotlightIndexer.index(record)
        scheduleFinish()
        return await run(id: id)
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
        guard let video = ScanFiles.existingFile("video.mov", id: id),
              FileManager.default.fileExists(atPath: video.path) else {
            record.statusRaw = ScanStatus.failed.rawValue
            record.failureMessage = "The video is no longer on this device."
            record.failureRetryable = false
            try? context.save()
            return true
        }

        await startActivity(id: id, title: record.title)
        if Task.isCancelled {
            await endActivity(id: id, line: "Paused", finalFraction: nil)
            return false
        }
        let checkpointURL = ScanFiles.existingFile("checkpoint.json", id: id)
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
                recognitionLanguages: RecognitionLanguagePolicy.configuredLanguages,
                automaticallyDetectsLanguage: RecognitionLanguagePolicy.isAutomatic,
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
            // The scan may have been deleted while the read was running.
            // Never write back, re-index, or recreate its folder after that.
            let currentDescriptor = FetchDescriptor<ScanRecord>(predicate: #Predicate { $0.id == identifier })
            guard let current = try? context.fetch(currentDescriptor).first,
                  !current.isDeleted,
                  current.status == .processing else {
                await endActivity(id: id, line: "Cancelled", finalFraction: nil)
                return false
            }
            current.title = draft.title
            current.plainText = draft.plainText
            current.summaryText = draft.summary
            current.averageConfidence = draft.averageConfidence
            current.durationSeconds = draft.duration
            current.cleanedWithFoundationModel = draft.cleanedWithModel
            current.recognitionLanguage = draft.recognitionLanguage
            current.recognitionWarning = draft.recognitionWarning
            current.statusRaw = ScanStatus.ready.rawValue
            current.failureMessage = nil
            current.failureRetryable = nil
            if let jpeg = draft.thumbnailJPEG,
               let thumb = ScanFiles.existingFile("thumbnail.jpg", id: id) {
                try? jpeg.write(to: thumb, options: .atomic)
                current.thumbnailFileName = "thumbnail.jpg"
                if let small = ScanFiles.downsampledJPEG(from: thumb),
                   let smallURL = ScanFiles.existingFile(ScanFiles.smallThumbnailName, id: id) {
                    try? small.write(to: smallURL, options: .atomic)
                }
            }
            if let checkpointURL {
                try? FileManager.default.removeItem(at: checkpointURL)
            }
            try? context.save()
            SpotlightIndexer.index(current)
            await endActivity(id: id, line: "Text is ready", finalFraction: 1)
            Haptics.success()
            return true
        } catch is CancellationError {
            await endActivity(id: id, line: "Paused", finalFraction: nil)
            return false
        } catch {
            let currentDescriptor = FetchDescriptor<ScanRecord>(predicate: #Predicate { $0.id == identifier })
            guard let current = try? context.fetch(currentDescriptor).first,
                  !current.isDeleted,
                  current.status == .processing else {
                await endActivity(id: id, line: "Cancelled", finalFraction: nil)
                return false
            }
            current.statusRaw = ScanStatus.failed.rawValue
            current.failureMessage = error.localizedDescription
            current.failureRetryable = ProcessingCoordinator.isRetryable(error)
            try? context.save()
            await endActivity(id: id, line: "Could not read the video", finalFraction: nil)
            Haptics.warning()
            return true
        }
    }

    private static func isRetryable(_ error: Error) -> Bool {
        if let sampler = error as? SamplerError {
            switch sampler {
            case .noVideo, .unreadable:
                return false
            }
        }
        return true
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
