import AVKit
import SwiftData
import SwiftUI
import UIKit
import WtrgtCore
import WtrgtKit

struct ScanDetailView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss
    let scan: ScanRecord
    var onDelete: (() -> Void)? = nil
    @State private var confirmDelete = false
    @State private var shareItem: ShareFile?
    @State private var pendingCleanupExportURL: URL?
    @State private var player: AVPlayer?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                if let player {
                    VideoPlayer(player: player)
                        .frame(height: 220)
                        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        .accessibilityLabel("Recorded video")
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text(scan.createdAt.formatted(date: .abbreviated, time: .shortened))
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    Text("\(scan.source.label) · \(confidenceLabel)")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                    if scan.cleanedWithFoundationModel {
                        Text("Cleaned up on this iPhone")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                if let summary = scan.summaryText, !summary.isEmpty {
                    Text(summary)
                        .font(.body)
                        .padding(16)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .wtrgtGlassPanel()
                }

                bodyContent
            }
            .padding(20)
        }
        .navigationTitle(scan.title)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Text", systemImage: "doc.plaintext") { export(.plainText) }
                    Button("Markdown", systemImage: "text.document") { export(.markdown) }
                    Button("PDF", systemImage: "doc.richtext") { export(.pdf) }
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
            Text("The video and extracted text are removed from this iPhone.")
        }
        .sheet(item: $shareItem, onDismiss: cleanupShareFile) { item in
            ActivityShare(items: [item.url])
        }
        .onAppear {
            guard player == nil, let url = videoURL else { return }
            player = AVPlayer(url: url)
        }
        .onDisappear {
            player?.pause()
        }
    }

    @ViewBuilder
    private var bodyContent: some View {
        switch scan.status {
        case .processing:
            VStack(alignment: .leading, spacing: 8) {
                ProgressView("Reading this video")
                Text("You can leave wtrgt. The read continues on this iPhone.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }
        case .failed:
            ContentUnavailableView(
                "Could not read this video",
                systemImage: "exclamationmark.triangle",
                description: Text(scan.failureMessage ?? "The file could not be processed.")
            )
        case .ready:
            if scan.plainText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                ContentUnavailableView(
                    "No text was recognized in this video.",
                    systemImage: "text.magnifyingglass"
                )
            } else {
                Text(scan.plainText)
                    .font(.body)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }

    private var confidenceLabel: String {
        let percent = Int((min(1, max(0, scan.averageConfidence)) * 100).rounded())
        return "\(percent)% confidence"
    }

    private var videoURL: URL? {
        guard scan.videoFileName != nil,
              let url = try? ScanFiles.file("video.mov", id: scan.id),
              FileManager.default.fileExists(atPath: url.path) else { return nil }
        return url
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
        SpotlightIndexer.remove(scan.id)
        ScanFiles.remove(id: scan.id)
        modelContext.delete(scan)
        try? modelContext.save()
        Haptics.success()
        dismiss()
    }
}

struct ShareFile: Identifiable {
    let id = UUID()
    let url: URL
}

struct ActivityShare: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ controller: UIActivityViewController, context: Context) {}
}
