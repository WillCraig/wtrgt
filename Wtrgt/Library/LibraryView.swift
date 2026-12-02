import CoreTransferable
import PhotosUI
import SwiftData
import SwiftUI
import UIKit
import UniformTypeIdentifiers
import WtrgtKit

struct LibraryView: View {
    enum Mode {
        case browse
        case search
    }

    var mode: Mode

    @Environment(LaunchRouter.self) private var router
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ScanRecord.createdAt, order: .reverse) private var scans: [ScanRecord]
    @State private var path: [UUID] = []
    @State private var query = ""
    @State private var photoItem: PhotosPickerItem?
    @State private var showFiles = false
    @State private var importError: String?
    @State private var showModel = false
    @State private var pendingDelete: UUID?

    var body: some View {
        NavigationStack(path: $path) {
            Group {
                if visible.isEmpty {
                    empty
                } else {
                    List {
                        ForEach(visible) { scan in
                            NavigationLink(value: scan.id) {
                                ScanRow(scan: scan)
                            }
                            .accessibilityIdentifier(A11y.scanRow(scan.id))
                            .swipeActions {
                                Button(role: .destructive) {
                                    pendingDelete = scan.id
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                    .listStyle(.plain)
                }
            }
            .navigationTitle(mode == .browse ? "Library" : "Search")
            .navigationDestination(for: UUID.self) { id in
                if let scan = scans.first(where: { $0.id == id }) {
                    ScanDetailView(scan: scan) {
                        path.removeAll()
                        delete(scan)
                    }
                } else {
                    ContentUnavailableView(
                        "Scan unavailable",
                        systemImage: "doc",
                        description: Text("This scan is no longer on this iPhone.")
                    )
                }
            }
            .toolbar { toolbar }
        }
        .modifier(LibrarySearch(enabled: mode == .search, query: $query))
        .sheet(isPresented: $showModel) {
            ModelStudioView()
        }
        .fileImporter(
            isPresented: $showFiles,
            allowedContentTypes: [.movie, .mpeg4Movie, .quickTimeMovie, .video]
        ) { result in
            importFile(result)
        }
        .onChange(of: photoItem) { _, item in
            guard let item else { return }
            Task { await importPhoto(item) }
        }
        .onChange(of: router.spotlightScanID) { _, id in
            guard let id, mode == .browse else { return }
            path = [id]
            router.spotlightScanID = nil
        }
        .alert("Could not import that video", isPresented: importPresented) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(importError ?? "")
        }
        .confirmationDialog(
            "Delete scan",
            isPresented: deletePresented,
            titleVisibility: .visible
        ) {
            Button("Delete scan", role: .destructive) {
                if let id = pendingDelete, let scan = scans.first(where: { $0.id == id }) {
                    delete(scan)
                }
                pendingDelete = nil
            }
        } message: {
            Text("The video and extracted text are removed from this iPhone.")
        }
    }

    private var visible: [ScanRecord] {
        guard mode == .search else { return scans }
        let trimmed = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return scans }
        return scans.filter { scan in
            scan.title.localizedStandardContains(trimmed)
                || scan.plainText.localizedStandardContains(trimmed)
                || (scan.summaryText?.localizedStandardContains(trimmed) ?? false)
        }
    }

    @ViewBuilder
    private var empty: some View {
        if mode == .search && !query.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            ContentUnavailableView.search(text: query)
                .accessibilityIdentifier(A11y.noResults)
        } else if mode == .search {
            ContentUnavailableView(
                "Search scans",
                systemImage: "magnifyingglass",
                description: Text("Find a title, a line of text, or a summary.")
            )
            .accessibilityIdentifier(A11y.searchField)
        } else {
            ContentUnavailableView {
                Label("No scans yet", systemImage: "text.viewfinder")
            } description: {
                Text("Record a page, or bring in a video you already have.")
            } actions: {
                Button("Record a page") {
                    router.openCapture()
                }
                .wtrgtGlassButton(prominent: true)
            }
            .accessibilityIdentifier(A11y.emptyLibrary)
        }
    }

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        if mode == .browse {
            ToolbarItem(placement: .topBarLeading) {
                Button {
                    showModel = true
                } label: {
                    Image(systemName: "apple.intelligence")
                }
                .accessibilityIdentifier(A11y.modelButton)
                .accessibilityLabel("On-device model")
            }
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    PhotosPicker(selection: $photoItem, matching: .videos) {
                        Label("Photos", systemImage: "photo.on.rectangle")
                    }
                    .accessibilityIdentifier(A11y.importPhotos)
                    Button("Files", systemImage: "folder") {
                        showFiles = true
                    }
                    .accessibilityIdentifier(A11y.importFiles)
                } label: {
                    Image(systemName: "plus")
                }
                .accessibilityIdentifier(A11y.importMenu)
                .accessibilityLabel("Import video")
            }
        }
    }

    private var importPresented: Binding<Bool> {
        Binding(
            get: { importError != nil },
            set: { if !$0 { importError = nil } }
        )
    }

    private var deletePresented: Binding<Bool> {
        Binding(
            get: { pendingDelete != nil },
            set: { if !$0 { pendingDelete = nil } }
        )
    }

    private func importFile(_ result: Result<URL, Error>) {
        switch result {
        case .failure(let error):
            importError = error.localizedDescription
        case .success(let url):
            let started = url.startAccessingSecurityScopedResource()
            defer {
                if started { url.stopAccessingSecurityScopedResource() }
            }
            do {
                let destination = FileManager.default.temporaryDirectory
                    .appendingPathComponent("wtrgt-file-\(UUID().uuidString).mov")
                if FileManager.default.fileExists(atPath: destination.path) {
                    try FileManager.default.removeItem(at: destination)
                }
                try FileManager.default.copyItem(at: url, to: destination)
                ProcessingCoordinator.shared.importVideo(at: destination, source: ScanSource.files.rawValue)
            } catch {
                importError = error.localizedDescription
            }
        }
    }

    private func importPhoto(_ item: PhotosPickerItem) async {
        defer { photoItem = nil }
        do {
            guard let movie = try await item.loadTransferable(type: VideoImport.self) else {
                importError = "That video could not be opened."
                return
            }
            ProcessingCoordinator.shared.importVideo(at: movie.url, source: ScanSource.photos.rawValue)
        } catch {
            importError = error.localizedDescription
        }
    }

    private func delete(_ scan: ScanRecord) {
        SpotlightIndexer.remove(scan.id)
        ScanFiles.remove(id: scan.id)
        modelContext.delete(scan)
        try? modelContext.save()
        Haptics.success()
    }
}

private struct LibrarySearch: ViewModifier {
    var enabled: Bool
    @Binding var query: String

    @ViewBuilder
    func body(content: Content) -> some View {
        if enabled {
            content.searchable(text: $query, prompt: "Search scans")
        } else {
            content
        }
    }
}

struct ScanRow: View {
    let scan: ScanRecord

    var body: some View {
        HStack(spacing: 12) {
            thumbnail
            VStack(alignment: .leading, spacing: 4) {
                Text(scan.title)
                    .font(.body.weight(.semibold))
                    .lineLimit(1)
                Text(scan.createdAt.formatted(date: .abbreviated, time: .shortened))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                status
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 4)
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder
    private var status: some View {
        switch scan.status {
        case .processing:
            ProgressView("Reading")
                .font(.caption)
                .controlSize(.small)
        case .failed:
            Text(scan.failureMessage ?? "Could not read this video.")
                .font(.caption)
                .foregroundStyle(.red)
                .lineLimit(2)
        case .ready:
            Text(scan.source.label)
                .font(.caption)
                .foregroundStyle(.secondary)
        }
    }

    @ViewBuilder
    private var thumbnail: some View {
        if let name = scan.thumbnailFileName,
           let url = try? ScanFiles.file(name, id: scan.id),
           let data = try? Data(contentsOf: url),
           let image = UIImage(data: data) {
            Image(uiImage: image)
                .resizable()
                .scaledToFill()
                .frame(width: 54, height: 72)
                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        } else {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.accentColor.opacity(0.16))
                .frame(width: 54, height: 72)
                .overlay {
                    Image(systemName: scan.status == .processing ? "hourglass" : "text.page")
                        .foregroundStyle(Color.accentColor)
                }
        }
    }
}

struct VideoImport: Transferable {
    let url: URL

    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(contentType: .movie) { movie in
            SentTransferredFile(movie.url)
        } importing: { received in
            try Self.copy(received.file)
        }
    }

    private static func copy(_ source: URL) throws -> VideoImport {
        let destination = FileManager.default.temporaryDirectory
            .appendingPathComponent("wtrgt-photo-\(UUID().uuidString).mov")
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: source, to: destination)
        return VideoImport(url: destination)
    }
}
