import AVFoundation
import Foundation
import Observation
import SwiftUI
import UIKit
import WtrgtCore
import WtrgtKit

@MainActor
@Observable
final class CaptureModel {
    enum Phase: Equatable {
        case preparing
        case ready
        case recording
        case denied
        case failed(String)
    }

    var phase: Phase = .preparing
    var overlayCollapsed = false
    var transcript = Transcript.empty
    var highlights: [TextBlock] = []
    var imageSize = CGSize(width: 1, height: 1)
    var startedAt: Date?

    private let session = CaptureSession()
    private var incrementalMerger = IncrementalTextMerger()
    private var nextFrameIndex = 0
    private var recognition: Task<Void, Never>?
    private var recognitionBusy = false
    private var handlersInstalled = false
    private var lastAnnouncedLine = ""
    private var lastAnnouncementDate = Date.distantPast

    var previewSession: AVCaptureSession { session.session }

    var isRecording: Bool { phase == .recording }

    var recordLabel: String {
        isRecording ? "Stop recording" : "Start recording"
    }

    func activate() async {
        if ProcessInfo.processInfo.arguments.contains(UITestFixtures.seedTranscriptArgument) {
            phase = .recording
            startedAt = .now
            transcript = Transcript(
                blocks: [],
                lines: ["Quarterly invoice", "Total 40"],
                plainText: "Quarterly invoice\nTotal 40",
                averageConfidence: 0.92
            )
            return
        }
        if phase == .ready || phase == .recording {
            session.start()
            return
        }
        if !handlersInstalled {
            installHandlers()
            handlersInstalled = true
        }
        phase = .preparing
        if let message = await session.prepare() {
            phase = message == "Camera access is off." ? .denied : .failed(message)
            return
        }
        phase = .ready
        session.start()
    }

    func attach(preview: AVCaptureVideoPreviewLayer) {
        session.attach(preview: preview)
    }

    func pauseIfIdle() {
        guard phase != .recording else { return }
        session.stop()
    }

    private func installHandlers() {
        session.setHandlers(
            frames: { [weak self] frame in
                Task { @MainActor in
                    self?.consume(frame)
                }
            },
            recording: { [weak self] isRecording in
                Task { @MainActor in
                    guard let self else { return }
                    if isRecording {
                        self.phase = .recording
                        self.startedAt = .now
                    } else if self.phase == .recording {
                        self.phase = .ready
                        self.startedAt = nil
                    }
                }
            },
            finished: { [weak self] url, message in
                Task { @MainActor in
                    guard let self else { return }
                    self.phase = .ready
                    self.startedAt = nil
                    UIApplication.shared.isIdleTimerDisabled = false
                    if let message {
                        self.phase = .failed(message)
                        Haptics.warning()
                        return
                    }
                    guard let url else { return }
                    Haptics.recordStopped()
                    ProcessingCoordinator.shared.importVideo(at: url, source: ScanSource.camera.rawValue)
                }
            },
            failed: { [weak self] message in
                Task { @MainActor in
                    self?.phase = .failed(message)
                }
            }
        )
    }

    func toggleRecording() {
        switch phase {
        case .ready:
            let url = FileManager.default.temporaryDirectory
                .appendingPathComponent("wtrgt-\(UUID().uuidString).mov")
            incrementalMerger.reset()
            highlights.removeAll()
            transcript = .empty
            lastAnnouncedLine = ""
            lastAnnouncementDate = .distantPast
            nextFrameIndex = 0
            UIApplication.shared.isIdleTimerDisabled = true
            Haptics.recordStarted()
            session.startRecording(to: url)
        case .recording:
            session.stopRecording()
        case .preparing, .denied, .failed:
            break
        }
    }

    private func consume(_ frame: LiveFrame) {
        imageSize = CGSize(width: frame.image.width, height: frame.image.height)
        guard phase == .recording, !recognitionBusy else { return }
        recognitionBusy = true
        let image = frame.image
        let time = frame.time
        let frameIndex = nextFrameIndex
        nextFrameIndex += 1
        recognition = Task {
            let read = await VisionTextRecognizer.read(
                image: image,
                frameIndex: frameIndex,
                timestamp: time,
                level: .fast,
                includeTables: false
            )
            recognitionBusy = false
            guard !Task.isCancelled, phase == .recording else { return }
            transcript = incrementalMerger.absorb(read.fragments)
            announceNewLineIfNeeded()
            highlights = read.fragments.map { fragment in
                TextBlock(
                    id: fragment.id,
                    text: fragment.text,
                    confidence: fragment.confidence,
                    bounds: fragment.bounds,
                    frameIndexes: [fragment.frameIndex]
                )
            }
        }
    }

    /// Posts a throttled VoiceOver announcement for the newest line instead
    /// of talking over the user on every recognized frame.
    private func announceNewLineIfNeeded() {
        guard let newest = transcript.lines.last, !newest.isEmpty, newest != lastAnnouncedLine else { return }
        let now = Date()
        guard now.timeIntervalSince(lastAnnouncementDate) >= 3 else { return }
        lastAnnouncedLine = newest
        lastAnnouncementDate = now
        UIAccessibility.post(notification: .announcement, argument: newest)
    }
}
