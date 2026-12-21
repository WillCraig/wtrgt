import SwiftUI
import UIKit
import WtrgtKit

struct CaptureView: View {
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @State private var model = CaptureModel()
    @ScaledMetric(relativeTo: .title2) private var scaledRecordSide: CGFloat = 72

    private var recordSide: CGFloat {
        if verticalSizeClass == .compact {
            return min(max(scaledRecordSide, 60), 72)
        }
        return min(max(scaledRecordSide, 68), 88)
    }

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

            GeometryReader { proxy in
                let foldRegions = Self.foldRegions(in: proxy)
                if verticalSizeClass == .compact {
                    landscapeHUD(in: proxy.size, foldRegions: foldRegions)
                } else if horizontalSizeClass == .regular && proxy.size.width >= 680 {
                    regularHUD(in: proxy.size, foldRegions: foldRegions)
                } else {
                    compactPortraitHUD(in: proxy.size, foldRegions: foldRegions)
                }
            }
        }
    }

    /// Active fold/division bands reported by the system on foldable devices.
    /// Empty on normal iPhones and on systems before the API exists. The
    /// compile-time guard keeps Xcode 26 / iOS 26 SDK builds working.
    private static func foldRegions(in proxy: GeometryProxy) -> [CGRect] {
        #if swift(>=6.4)
        if #available(iOS 27.1, *) {
            return proxy.reservedRegions(kind: .division)
                .filter(\.isActive)
                .map(\.frame)
                .filter { $0.width > 0 && $0.height > 0 }
        }
        #endif
        return []
    }

    private func horizontalBand(in size: CGSize, regions: [CGRect]) -> CGRect? {
        regions.first { region in
            region.width >= size.width * 0.55 && region.height <= max(80, region.width * 0.25)
        }
    }

    private func verticalBand(in size: CGSize, regions: [CGRect]) -> CGRect? {
        regions.first { region in
            region.height >= size.height * 0.55 && region.width <= max(80, region.height * 0.25)
        }
    }

    private func compactPortraitHUD(in size: CGSize, foldRegions: [CGRect]) -> some View {
        if let band = horizontalBand(in: size, regions: foldRegions) {
            let topHeight = max(0, band.minY)
            let bottomHeight = max(0, size.height - band.maxY)
            return AnyView(
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 14) {
                        HStack {
                            Wordmark()
                                .foregroundStyle(.white)
                            Spacer()
                            collapseButton
                        }
                        Spacer(minLength: 8)
                        if model.isRecording && !model.overlayCollapsed {
                            transcript(maxHeight: max(56, min(200, topHeight - 110)))
                                .frame(maxWidth: 520)
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .frame(height: topHeight, alignment: .top)

                    Color.clear.frame(height: band.height)

                    recordButton
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal, 16)
                        .padding(.bottom, min(20, max(8, bottomHeight * 0.15)))
                        .frame(height: bottomHeight, alignment: .bottom)
                }
            )
        }
        return AnyView(
            VStack(alignment: .leading, spacing: 14) {
                HStack {
                    Wordmark()
                        .foregroundStyle(.white)
                    Spacer()
                    collapseButton
                }

                Spacer(minLength: 8)

                GlassEffectContainer(spacing: 14) {
                    VStack(spacing: 14) {
                        if model.isRecording && !model.overlayCollapsed {
                            transcript(maxHeight: min(200, max(96, size.height * 0.28)))
                                .frame(maxWidth: 520)
                        }
                        recordButton
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 12)
            .padding(.bottom, 20)
        )
    }

    private func landscapeHUD(in size: CGSize, foldRegions: [CGRect]) -> some View {
        if let band = verticalBand(in: size, regions: foldRegions) {
            return AnyView(
                HStack(alignment: .center, spacing: 0) {
                    VStack(alignment: .leading, spacing: 12) {
                        Wordmark()
                            .foregroundStyle(.white)
                        Spacer(minLength: 8)
                        if model.isRecording && !model.overlayCollapsed {
                            transcript(maxHeight: min(160, max(88, size.height * 0.48)))
                                .frame(maxWidth: min(460, max(120, band.minX - 32)), alignment: .leading)
                        }
                    }
                    .padding(.leading, 16)
                    .padding(.vertical, 12)
                    .frame(width: max(0, band.minX), alignment: .leading)

                    Color.clear.frame(width: band.width)

                    GlassEffectContainer(spacing: 12) {
                        VStack(spacing: 12) {
                            collapseButton
                            Spacer(minLength: 0)
                            recordButton
                            Spacer(minLength: 0)
                        }
                        .frame(width: max(recordSide + 12, 84))
                    }
                    .padding(.horizontal, 16)
                    .padding(.vertical, 12)
                    .frame(maxWidth: .infinity)
                }
            )
        }
        if let band = horizontalBand(in: size, regions: foldRegions) {
            return AnyView(
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Wordmark().foregroundStyle(.white)
                            Spacer()
                            collapseButton
                        }
                        if model.isRecording && !model.overlayCollapsed {
                            transcript(maxHeight: max(56, min(120, band.minY - 80)))
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .frame(height: max(0, band.minY), alignment: .top)

                    Color.clear.frame(height: band.height)

                    recordButton
                        .frame(maxWidth: .infinity)
                        .frame(height: max(0, size.height - band.maxY), alignment: .bottom)
                        .padding(.bottom, 8)
                }
            )
        }
        return AnyView(
            HStack(alignment: .center, spacing: 16) {
                VStack(alignment: .leading, spacing: 12) {
                    Wordmark()
                        .foregroundStyle(.white)
                    Spacer(minLength: 8)
                    if model.isRecording && !model.overlayCollapsed {
                        transcript(maxHeight: min(160, max(88, size.height * 0.48)))
                            .frame(maxWidth: min(460, size.width * 0.58), alignment: .leading)
                    }
                }

                Spacer(minLength: 8)

                GlassEffectContainer(spacing: 12) {
                    VStack(spacing: 12) {
                        collapseButton
                        Spacer(minLength: 0)
                        recordButton
                        Spacer(minLength: 0)
                    }
                    .frame(width: max(recordSide + 12, 84))
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        )
    }

    private func regularHUD(in size: CGSize, foldRegions: [CGRect]) -> some View {
        if let band = verticalBand(in: size, regions: foldRegions) {
            return AnyView(
                HStack(alignment: .top, spacing: 0) {
                    VStack(alignment: .leading, spacing: 16) {
                        HStack {
                            Wordmark().foregroundStyle(.white)
                            Spacer()
                            collapseButton
                        }
                        Spacer(minLength: 12)
                        if model.isRecording && !model.overlayCollapsed {
                            transcript(maxHeight: min(320, max(120, size.height * 0.42)))
                                .frame(maxWidth: min(400, max(160, band.minX - 56)), alignment: .leading)
                        }
                    }
                    .padding(.leading, 28)
                    .padding(.top, 16)
                    .padding(.bottom, 28)
                    .frame(width: max(0, band.minX), alignment: .leading)

                    Color.clear.frame(width: band.width)

                    recordButton
                        .frame(width: max(recordSide + 24, 104))
                        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                        .padding(.trailing, 28)
                        .padding(.bottom, 28)
                }
            )
        }
        if let band = horizontalBand(in: size, regions: foldRegions) {
            return AnyView(
                VStack(spacing: 0) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack {
                            Wordmark().foregroundStyle(.white)
                            Spacer()
                            collapseButton
                        }
                        if model.isRecording && !model.overlayCollapsed {
                            transcript(maxHeight: max(60, min(200, band.minY - 100)))
                        }
                    }
                    .padding(.horizontal, 28)
                    .padding(.top, 16)
                    .frame(height: max(0, band.minY), alignment: .top)

                    Color.clear.frame(height: band.height)

                    recordButton
                        .frame(maxWidth: .infinity)
                        .frame(height: max(0, size.height - band.maxY), alignment: .bottom)
                        .padding(.bottom, 20)
                }
            )
        }
        return AnyView(
            VStack(alignment: .leading, spacing: 16) {
                HStack {
                    Wordmark()
                        .foregroundStyle(.white)
                    Spacer()
                    collapseButton
                }

                Spacer(minLength: 12)

                GlassEffectContainer(spacing: 16) {
                    if model.isRecording && !model.overlayCollapsed {
                        HStack(alignment: .bottom, spacing: 20) {
                            transcript(maxHeight: min(320, max(160, size.height * 0.42)))
                                .frame(width: min(400, size.width * 0.44))
                            Spacer(minLength: 0)
                            recordButton
                                .frame(width: max(recordSide + 24, 104))
                        }
                    } else {
                        recordButton
                            .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(.horizontal, 28)
            .padding(.top, 16)
            .padding(.bottom, 28)
        )
    }

    private var collapseButton: some View {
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

    private var transcriptText: String {
        model.transcript.plainText.isEmpty ? "Point the camera at the page." : model.transcript.plainText
    }

    private func transcript(maxHeight: CGFloat) -> some View {
        ScrollView {
            Text(transcriptText)
                .font(.body)
                .foregroundStyle(.primary)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .frame(maxHeight: maxHeight)
        .padding(16)
        .wtrgtGlassPanel()
        .accessibilityElement(children: .ignore)
        .accessibilityIdentifier(A11y.liveTranscript)
        .accessibilityLabel("Live transcript")
        .accessibilityValue(transcriptText)
    }

    private var recordButton: some View {
        VStack(spacing: verticalSizeClass == .compact ? 6 : 8) {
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
    }

    private var permission: some View {
        centeredScrollableMessage {
            ContentUnavailableView {
                Label("Camera access is off", systemImage: "video.slash")
            } description: {
                Text("wtrgt reads text from what you record. The video stays on this device.")
            } actions: {
                Button("Open Settings") {
                    guard let url = URL(string: UIApplication.openSettingsURLString) else { return }
                    UIApplication.shared.open(url)
                }
                .wtrgtGlassButton(prominent: true)
            }
            .accessibilityIdentifier(A11y.captureDenied)
        }
    }

    private func failure(_ message: String) -> some View {
        centeredScrollableMessage {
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
    }

    private func centeredScrollableMessage<Content: View>(
        @ViewBuilder _ content: () -> Content
    ) -> some View {
        let message = content()
        return GeometryReader { proxy in
            ScrollView {
                message
                    .frame(maxWidth: 520)
                    .padding(horizontalSizeClass == .regular ? 24 : 16)
                    .frame(maxWidth: .infinity, minHeight: proxy.size.height)
            }
            .scrollBounceBehavior(.basedOnSize)
        }
    }

    private func elapsed(since start: Date, now: Date) -> String {
        let seconds = max(0, Int(now.timeIntervalSince(start)))
        return String(format: "%d:%02d", seconds / 60, seconds % 60)
    }
}
