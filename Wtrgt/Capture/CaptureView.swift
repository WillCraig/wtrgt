import SwiftUI
import UIKit
import WtrgtKit

struct CaptureView: View {
    @State private var model = CaptureModel()
    @ScaledMetric(relativeTo: .largeTitle) private var recordSide: CGFloat = 76

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            switch model.phase {
            case .denied:
                permission
            case .failed(let message):
                failure(message)
            case .preparing, .ready, .recording:
                camera
            }
        }
        .task { await model.activate() }
        .onDisappear { model.pauseIfIdle() }
        .preferredColorScheme(.dark)
    }

    private var camera: some View {
        ZStack {
            CameraPreview(session: model.previewSession) { layer in
                model.attach(preview: layer)
            }
            .ignoresSafeArea()

            if model.isRecording && !model.overlayCollapsed {
                RecognitionOverlay(blocks: model.highlights, imageSize: model.imageSize)
                    .ignoresSafeArea()
            }

            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Wordmark()
                        .foregroundStyle(.white)
                    Spacer()
                    Button {
                        model.overlayCollapsed.toggle()
                    } label: {
                        Image(systemName: model.overlayCollapsed ? "text.bubble" : "chevron.down")
                            .font(.body.weight(.semibold))
                            .frame(width: 44, height: 44)
                    }
                    .wtrgtGlassButton(prominent: false)
                    .accessibilityIdentifier(A11y.collapseTranscript)
                    .accessibilityLabel(model.overlayCollapsed ? "Show live text" : "Hide live text")
                }

                Spacer()

                GlassEffectContainer(spacing: 16) {
                    VStack(spacing: 16) {
                        if model.isRecording && !model.overlayCollapsed {
                            transcript
                        }
                        recordButton
                    }
                }
            }
            .padding(.horizontal, 20)
            .padding(.top, 12)
            .padding(.bottom, 28)
        }
    }

    private var transcript: some View {
        ScrollView {
            Text(model.transcript.plainText.isEmpty ? "Point the camera at the page." : model.transcript.plainText)
                .font(.body)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .textSelection(.enabled)
        }
        .frame(maxHeight: 200)
        .padding(16)
        .wtrgtGlassPanel()
        .accessibilityIdentifier(A11y.liveTranscript)
        .accessibilityLabel("Live transcript")
    }

    private var recordButton: some View {
        VStack(spacing: 8) {
            if let startedAt = model.startedAt {
                TimelineView(.periodic(from: startedAt, by: 1)) { context in
                    Text(elapsed(since: startedAt, now: context.date))
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.white)
                        .accessibilityLabel("Recording time \(elapsed(since: startedAt, now: context.date))")
                }
            }
            Button(action: model.toggleRecording) {
                Image(systemName: model.isRecording ? "stop.fill" : "circle.fill")
                    .font(.title2)
                    .frame(width: recordSide, height: recordSide)
            }
            .wtrgtGlassButton(prominent: true)
            .tint(model.isRecording ? .red : .white)
            .disabled(model.phase == .preparing)
            .accessibilityIdentifier(A11y.recordButton)
            .accessibilityLabel(model.recordLabel)
        }
        .frame(maxWidth: .infinity)
    }

    private var permission: some View {
        ContentUnavailableView {
            Label("Camera access is off", systemImage: "video.slash")
        } description: {
            Text("wtrgt reads text from what you record. The video stays on this iPhone.")
        } actions: {
            Button("Open Settings") {
                guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                UIApplication.shared.open(url)
            }
            .wtrgtGlassButton(prominent: true)
        }
        .accessibilityIdentifier(A11y.captureDenied)
    }

    private func failure(_ message: String) -> some View {
        ContentUnavailableView {
            Label("Camera unavailable", systemImage: "video.slash")
        } description: {
            Text(message)
        } actions: {
            Button("Try again") {
                Task { await model.activate() }
            }
            .wtrgtGlassButton(prominent: true)
        }
        .accessibilityIdentifier(A11y.captureError)
        .accessibilityLabel(message)
    }

    private func elapsed(since start: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(start)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
