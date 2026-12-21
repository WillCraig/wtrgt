import AVKit
import SwiftData
import SwiftUI
import UIKit
import WtrgtCore
import WtrgtKit

struct ScanDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass
    @Environment(\.dynamicTypeSize) private var dynamicTypeSize
    let scan: ScanRecord
    var onDelete: (() -> Void)? = nil
    @State private var confirmDelete = false
    @State private var shareItem: ShareFile?
    @State private var pendingCleanupExportURL: URL?
    @State private var player: AVPlayer?
    @State private var isEditing = false
    @State private var draftText = ""
    @State private var editor = ScanTextEditController()
    @State private var editRevision = 0

    var body: some View {
        GeometryReader { proxy in
            let trimmedSummary = scan.summaryText?.trimmingCharacters(in: .whitespacesAndNewlines)
            let hasSummary = !(trimmedSummary?.isEmpty ?? true)
            let hasVideo = player != nil
            let useSideBySide = shouldUseSideBySide(
                size: proxy.size,
                hasVideo: hasVideo,
                hasSummary: hasSummary
            )
            let padding: CGFloat = horizontalSizeClass == .regular ? 24 : 16

            if useSideBySide {
                sideBySideContent(
                    size: proxy.size,
                    padding: padding,
                    summary: hasSummary ? trimmedSummary : nil
                )
            } else {
                stackedContent(
                    size: proxy.size,
                    padding: padding,
                    summary: hasSummary ? trimmedSummary : nil
                )
            }
        }
        .navigationTitle(scan.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Text", systemImage: "doc.plaintext") { export(.plainText) }
                    Button("Markdown", systemImage: "text.document") { export(.markdown) }
                    Button("PDF", systemImage: "doc.richtext") { export(.pdf) }
                    if scan.status == .ready && videoURL != nil {
                        Divider()
                        Button("Re-read video", systemImage: "arrow.clockwise") {
                            reread()
                        }
                        .accessibilityIdentifier(A11y.rereadScan)
                    }
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityIdentifier(A11y.exportMenu)
                .accessibilityLabel("Export")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    copy()
                } label: {
                    Image(systemName: "doc.on.doc")
                }
                .accessibilityIdentifier(A11y.copyText)
                .accessibilityLabel("Copy text")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Button(role: .destructive) {
                    confirmDelete = true
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityIdentifier(A11y.deleteScan)
                .accessibilityLabel("Delete")
            }
        }
        .confirmationDialog("Delete scan", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete scan", role: .destructive) {
                delete()
            }
        } message: {
            Text("The video and extracted text are removed from this device.")
        }
        .sheet(item: $shareItem, onDismiss: cleanupShareFile) { item in
            ActivityShare(items: [item.shareValue])
        }
        .task(id: scan.id) {
            editor.configure(scan: scan, context: modelContext)
            player?.pause()
            if let url = videoURL {
                player = AVPlayer(url: url)
            } else {
                player = nil
            }
        }
        .onChange(of: scan.status) { _, status in
            if status != .ready {
                isEditing = false
            }
        }
        .onDisappear {
            player?.pause()
        }
    }

    private func shouldUseSideBySide(size: CGSize, hasVideo: Bool, hasSummary: Bool) -> Bool {
        guard !dynamicTypeSize.isAccessibilitySize else { return false }
        guard hasVideo || hasSummary else { return false }
        // Landscape phone split-view detail panes are often 440–560pt after the
        // sidebar and horizontal safe area, so the threshold has to be lower
        // than a full-screen regular width. Otherwise the extracted text sits
        // below the video and summary, off the short landscape window.
        if verticalSizeClass == .compact && size.width >= 400 {
            return true
        }
        if horizontalSizeClass == .regular && size.width >= 560 {
            return true
        }
        return false
    }

    private func sideBySideContent(size: CGSize, padding: CGFloat, summary: String?) -> some View {
        let hasVideo = player != nil
        let leadingFraction: CGFloat = hasVideo ? 0.44 : 0.36
        let leadingWidth = min(440, max(240, size.width * leadingFraction))
        let maxVideoHeight = verticalSizeClass == .compact
            ? max(140, size.height - 96)
            : min(340, max(200, size.height * 0.45))

        return HStack(alignment: .top, spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let player {
                        VideoPlayer(player: player)
                            .aspectRatio(16 / 9, contentMode: .fit)
                            .frame(maxWidth: .infinity, maxHeight: maxVideoHeight)
                            .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            .accessibilityLabel("Recorded video")
                    }

                    metadataSection

                    if let summary {
                        summaryCard(summary)
                    }

                    if let warning = scan.recognitionWarning {
                        recognitionWarning(warning)
                    }
                }
                .padding(padding)
            }
            .frame(width: leadingWidth)

            Divider()

            ScrollView {
                bodyContent
                    .frame(maxWidth: 680, alignment: .leading)
                    .padding(padding)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
        .frame(width: size.width, height: size.height, alignment: .topLeading)
    }

    private func stackedContent(size: CGSize, padding: CGFloat, summary: String?) -> some View {
        let maxVideoHeight = min(360, max(160, size.height * 0.42))

        return ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let player {
                    VideoPlayer(player: player)
                        .aspectRatio(16 / 9, contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: maxVideoHeight)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityLabel("Recorded video")
                }

                metadataSection

                if let summary {
                    summaryCard(summary)
                }

                if let warning = scan.recognitionWarning {
                    recognitionWarning(warning)
                }

                bodyContent
            }
            .frame(maxWidth: 720, alignment: .leading)
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .center)
        }
    }

    private var metadataSection: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(scan.createdAt.formatted(date: .abbreviated, time: .shortened))
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text("\(scan.source.label) · \(confidenceLabel)")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            if let language = scan.recognitionLanguage, !language.isEmpty {
                Text("Recognition: \(languageLabel(language))")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            if scan.cleanedWithFoundationModel {
                Text("Cleaned up on this device")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier(A11y.scanDetailMetadata)
    }

    private func languageLabel(_ value: String) -> String {
        if value == "Automatic" { return "Automatic" }
        let language = Locale.Language(identifier: value)
        return RecognitionLanguagePolicy.displayName(for: language)
    }

    private func summaryCard(_ summary: String) -> some View {
        Text(summary)
            .font(.body)
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .wtrgtGlassPanel()
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Summary")
            .accessibilityValue(summary)
            .accessibilityIdentifier(A11y.scanSummary)
    }

    private func recognitionWarning(_ warning: String) -> some View {
        Label(warning, systemImage: "exclamationmark.triangle.fill")
            .font(.footnote)
            .foregroundStyle(.primary)
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Color.yellow.opacity(0.18), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
            .accessibilityIdentifier(A11y.recognitionWarning)
    }

    @ViewBuilder
    private var bodyContent: some View {
        switch scan.status {
        case .processing:
            VStack(alignment: .leading, spacing: 8) {
                ProgressView("Reading this video")
                Text("You can leave wtrgt. The read continues on this device.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .failed:
            ContentUnavailableView {
                Label("Could not read this video", systemImage: "exclamationmark.triangle")
            } description: {
                Text(scan.failureMessage ?? "The file could not be processed.")
            } actions: {
                if scan.canRetry {
                    Button("Retry") {
                        Task { await ProcessingCoordinator.shared.retry(id: scan.id) }
                    }
                    .wtrgtGlassButton(prominent: true)
                    .accessibilityIdentifier(A11y.retryScan)
                }
            }
        case .ready:
            readyBody
        }
    }

    @ViewBuilder
    private var readyBody: some View {
        VStack(alignment: .leading, spacing: 12) {
            if isEditing {
                editingControls
                TextEditor(text: $draftText)
                    .font(.body)
                    .frame(minHeight: 240)
                    .padding(8)
                    .background(Color.secondary.opacity(0.08), in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12, style: .continuous)
                            .strokeBorder(Color.accentColor.opacity(0.4), lineWidth: 1)
                    )
                    .accessibilityIdentifier(A11y.scanDetailText)
                    .accessibilityLabel("Scan text")
            } else {
                if !scan.plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                    readControls
                    structuredBody
                } else {
                    ContentUnavailableView(
                        "No text was recognized in this video.",
                        systemImage: "text.magnifyingglass"
                    )
                    readControls
                }
            }
        }
    }

    private var editingControls: some View {
        HStack(spacing: 12) {
            Button("Done") {
                finishEditing()
            }
            .wtrgtGlassButton(prominent: true)
            .accessibilityIdentifier(A11y.doneEditing)

            Button("Cancel") {
                draftText = scan.plainText
                isEditing = false
            }
            .buttonStyle(.bordered)

            Spacer()
        }
    }

    private var readControls: some View {
        HStack(spacing: 12) {
            Button("Edit", systemImage: "pencil") {
                beginEditing()
            }
            .buttonStyle(.bordered)
            .accessibilityIdentifier(A11y.editScan)

            if editor.undoManager.canUndo {
                Button("Undo", systemImage: "arrow.uturn.backward") {
                    editor.undoManager.undo()
                    editRevision += 1
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(A11y.undoEdit)
            }

            if editor.undoManager.canRedo {
                Button("Redo", systemImage: "arrow.uturn.forward") {
                    editor.undoManager.redo()
                    editRevision += 1
                }
                .buttonStyle(.bordered)
                .accessibilityIdentifier(A11y.redoEdit)
            }

            Spacer()
        }
        .id(editRevision)
    }

    /// Paragraphs exposed to VoiceOver individually, with heading traits on
    /// lines that look like headings so the rotor can navigate the document.
    private var structuredBody: some View {
        let lines = scan.plainText.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        return VStack(alignment: .leading, spacing: 6) {
            ForEach(Array(lines.enumerated()), id: \.offset) { _, line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                if trimmed.isEmpty {
                    Spacer().frame(height: 6)
                } else if Self.looksLikeHeading(trimmed) {
                    Text(trimmed)
                        .font(.headline)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .accessibilityHeading(.h2)
                } else {
                    Text(line)
                        .font(.body)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier(A11y.scanDetailText)
    }

    static func looksLikeHeading(_ line: String) -> Bool {
        guard line.count >= 2, line.count <= 60 else { return false }
        guard !line.hasSuffix("."), !line.hasSuffix(","), !line.hasSuffix(";") else { return false }
        let letters = line.filter(\.isLetter)
        guard !letters.isEmpty else { return false }
        if line.hasSuffix(":") { return true }
        let upper = letters.filter(\.isUppercase).count
        return Double(upper) / Double(letters.count) >= 0.7
    }

    private var confidenceLabel: String {
        let percent = Int((min(1, max(0, scan.averageConfidence)) * 100).rounded())
        return "\(percent)% confidence"
    }

    private var videoURL: URL? {
        guard scan.videoFileName != nil,
              let url = ScanFiles.existingFile("video.mov", id: scan.id),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
    }

    private func beginEditing() {
        guard scan.status == .ready else { return }
        draftText = scan.plainText
        editor.configure(scan: scan, context: modelContext)
        isEditing = true
    }

    private func finishEditing() {
        let newText = draftText
        isEditing = false
        guard scan.status == .ready else { return }
        editor.configure(scan: scan, context: modelContext)
        editor.setText(newText)
        editRevision += 1
    }

    private func reread() {
        isEditing = false
        Task {
            await ProcessingCoordinator.shared.reprocess(id: scan.id)
        }
    }

    private func copy() {
        UIPasteboard.general.string = scan.plainText
        UIAccessibility.post(notification: .announcement, argument: "Copied the scan.")
        Haptics.success()
    }

    private func export(_ format: ExportFormat) {
        let request = ExportRequest(
            title: scan.title,
            scannedAt: scan.createdAt,
            body: scan.plainText,
            summary: scan.summaryText,
            averageConfidence: scan.averageConfidence,
            source: scan.source.label
        )
        let data = DocumentExporter.export(request, as: format)
        let name = DocumentExporter.suggestedFileName(scan.title, format: format, scannedAt: scan.createdAt)
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        do {
            cleanupShareFile()
            try data.write(to: url, options: .atomic)
            pendingCleanupExportURL = url
            shareItem = ShareFile(url: url)
        } catch {
            UIAccessibility.post(notification: .announcement, argument: "Could not export the scan.")
        }
    }

    private func cleanupShareFile() {
        guard let url = pendingCleanupExportURL else { return }
        pendingCleanupExportURL = nil
        TemporaryRecordingCleanup.removeTemporaryExport(url)
    }

    private func delete() {
        if let onDelete {
            onDelete()
            return
        }
        ProcessingCoordinator.shared.cancel(id: scan.id)
        SpotlightIndexer.remove(scan.id)
        ScanFiles.remove(id: scan.id)
        ThumbnailCache.shared.removeAll()
        modelContext.delete(scan)
        try? modelContext.save()
        Haptics.success()
        dismiss()
    }
}

/// Owns the detail screen's undo stack and writes edited text back to the
/// scan, refreshing the title fallback and Spotlight entry.
@MainActor
final class ScanTextEditController {
    let undoManager = UndoManager()
    private weak var scan: ScanRecord?
    private var context: ModelContext?

    func configure(scan: ScanRecord, context: ModelContext) {
        self.scan = scan
        self.context = context
    }

    func setText(_ newText: String) {
        guard let scan else { return }
        let oldText = scan.plainText
        guard oldText != newText else { return }
        apply(newText, to: scan)
        undoManager.registerUndo(withTarget: self) { target in
            MainActor.assumeIsolated {
                target.setText(oldText)
            }
        }
        undoManager.setActionName("Edit Text")
    }

    private func apply(_ text: String, to scan: ScanRecord) {
        let oldText = scan.plainText
        let oldTitle = scan.title
        let oldFallback = ScanWork.fallbackTitle(from: oldText)
        let newFallback = ScanWork.fallbackTitle(from: text)
        scan.plainText = text
        if oldTitle == oldFallback || oldTitle.hasPrefix("Scan ") || oldTitle == "Reading…" {
            scan.title = newFallback
        }
        try? context?.save()
        SpotlightIndexer.index(scan)
        Haptics.success()
    }
}

struct ShareFile: Identifiable {
    let id = UUID()
    let shareValue: Any

    init(url: URL) {
        shareValue = url
    }

    init(text: String) {
        shareValue = text
    }
}

struct ActivityShare: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
