import ActivityKit
import BackgroundTasks
import Foundation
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
    private var inFlight: [UUID: Task<Void, Never>] = [:]
    private var activities: [UUID: Activity<ProcessingActivityAttributes>] = [:]
    private var progressSinks: [UUID: (Double, String) -> Void] = [:]
    private var lastActivityUpdate: [UUID: Date] = [:]
    private var registeredContinued: Set<String> = []
    private var didRegisterFinish = false

    private init() {}

    func configure(_ container: ModelContainer) {
        self.container = container
        registerFinishIfNeeded()
        registerUnfinishedHandlers()
        let preserved = WtrgtLaunch.peekPendingVideo().map { Set([$0]) } ?? []
        Task.detached(priority: .utility) {
            TemporaryRecordingCleanup.sweepOrphanedRecordings(preserving: preserved)
        }
        Task { await resumeUnfinished() }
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
                self.submitContinued(id: id, title: record.title)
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

    func run(id: UUID) async {
        if let existing = inFlight[id] {
            await existing.value
            return
        }
        let task = Task { await self.work(id: id) }
        inFlight[id] = task
        await task.value
        inFlight[id] = nil
    }

    private func work(id: UUID) async {
        guard let context = container?.mainContext else { return }
        let identifier = id
        let descriptor = FetchDescriptor<ScanRecord>(predicate: #Predicate { $0.id == identifier })
        guard let record = try? context.fetch(descriptor).first else { return }
        guard record.status == .processing else { return }
        guard let video = try? ScanFiles.file("video.mov", id: id),
              FileManager.default.fileExists(atPath: video.path) else {
            record.statusRaw = ScanStatus.failed.rawValue
            record.failureMessage = "The video is no longer on this iPhone."
            try? context.save()
            return
        }

        await startActivity(id: id, title: record.title)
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
                return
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
            await endActivity(id: id, line: "Text is ready")
            Haptics.success()
        } catch is CancellationError {
            return
        } catch {
            record.statusRaw = ScanStatus.failed.rawValue
            record.failureMessage = error.localizedDescription
            try? context.save()
            await endActivity(id: id, line: "Could not read the video")
            Haptics.warning()
        }
    }

    private func report(id: UUID, fraction: Double, line: String) {
        progressSinks[id]?(fraction, line)
        let now = Date()
        if fraction < 0.999, let last = lastActivityUpdate[id], now.timeIntervalSince(last) < 0.4 {
            return
        }
        lastActivityUpdate[id] = now
        let state = ProcessingActivityAttributes.ContentState(fraction: fraction, statusLine: line)
        guard let activity = activities[id] else { return }
        let box = ActivityBox(value: activity)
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
        activities[id] = activity
    }

    private func endActivity(id: UUID, line: String) async {
        guard let activity = activities.removeValue(forKey: id) else { return }
        lastActivityUpdate[id] = nil
        let state = ProcessingActivityAttributes.ContentState(fraction: 1, statusLine: line)
        let box = ActivityBox(value: activity)
        await box.value.end(ActivityContent(state: state, staleDate: nil), dismissalPolicy: .immediate)
    }

    private func registerUnfinishedHandlers() {
        guard let context = container?.mainContext else { return }
        let descriptor = FetchDescriptor<ScanRecord>(
            predicate: #Predicate { $0.statusRaw == "processing" }
        )
        let records = (try? context.fetch(descriptor)) ?? []
        for record in records {
            registerContinuedHandler(id: record.id)
        }
    }

    private func registerContinuedHandler(id: UUID) {
        let identifier = "com.willcraig.wtrgt.continued.\(id.uuidString)"
        guard !registeredContinued.contains(identifier) else { return }
        registeredContinued.insert(identifier)
        BGTaskScheduler.shared.register(forTaskWithIdentifier: identifier, using: nil) { task in
            guard let continued = task as? BGContinuedProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            let box = ContinuedTaskBox(continued)
            box.onExpire {
                Task { @MainActor in
                    self.inFlight[id]?.cancel()
                }
            }
            Task { @MainActor in
                self.progressSinks[id] = { fraction, _ in
                    box.setFraction(fraction)
                }
                await self.run(id: id)
                self.progressSinks[id] = nil
                box.finish(success: true)
            }
        }
    }

    private func submitContinued(id: UUID, title: String) {
        let identifier = "com.willcraig.wtrgt.continued.\(id.uuidString)"
        registerContinuedHandler(id: id)
        let request = BGContinuedProcessingTaskRequest(
            identifier: identifier,
            title: "Reading \(title)",
            subtitle: "On this iPhone"
        )
        request.strategy = .fail
        try? BGTaskScheduler.shared.submit(request)
    }

    private func registerFinishIfNeeded() {
        guard !didRegisterFinish else { return }
        didRegisterFinish = true
        BGTaskScheduler.shared.register(
            forTaskWithIdentifier: "com.willcraig.wtrgt.finish-scan",
            using: nil
        ) { task in
            guard let processing = task as? BGProcessingTask else {
                task.setTaskCompleted(success: false)
                return
            }
            processing.expirationHandler = {
                Task { @MainActor in
                    self.inFlight.values.forEach { $0.cancel() }
                }
            }
            Task { @MainActor in
                await self.resumeUnfinished()
                processing.setTaskCompleted(success: true)
            }
        }
    }

    private func scheduleFinish() {
        let request = BGProcessingTaskRequest(identifier: "com.willcraig.wtrgt.finish-scan")
        request.requiresNetworkConnectivity = false
        request.requiresExternalPower = false
        request.earliestBeginDate = Date(timeIntervalSinceNow: 5 * 60)
        try? BGTaskScheduler.shared.submit(request)
    }

    private func resumeUnfinished() async {
        guard let context = container?.mainContext else { return }
        let descriptor = FetchDescriptor<ScanRecord>(
            predicate: #Predicate { $0.statusRaw == "processing" }
        )
        let records = (try? context.fetch(descriptor)) ?? []
        for record in records {
            await run(id: record.id)
        }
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
