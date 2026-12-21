import Foundation

public enum TemporaryRecordingCleanup {
    private static let exportExtensions: Set<String> = ["txt", "md", "pdf", "json"]

    public static func isManagedTemporaryVideo(
        _ url: URL,
        temporaryDirectory: URL = FileManager.default.temporaryDirectory
    ) -> Bool {
        let candidate = canonicalURL(url)
        let tempDir = canonicalURL(temporaryDirectory)
        guard candidate.deletingLastPathComponent() == tempDir else { return false }
        let name = candidate.lastPathComponent
        return name.hasPrefix("wtrgt-") && candidate.pathExtension.lowercased() == "mov"
    }

    public static func removeIfManagedVideo(
        _ url: URL,
        temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        fileManager: FileManager = .default
    ) {
        guard isManagedTemporaryVideo(url, temporaryDirectory: temporaryDirectory) else { return }
        try? fileManager.removeItem(at: url)
    }

    public static func isManagedTemporaryExport(
        _ url: URL,
        temporaryDirectory: URL = FileManager.default.temporaryDirectory
    ) -> Bool {
        let candidate = canonicalURL(url)
        let tempDir = canonicalURL(temporaryDirectory)
        guard candidate.deletingLastPathComponent() == tempDir else { return false }
        return exportExtensions.contains(candidate.pathExtension.lowercased())
    }

    public static func removeTemporaryExport(
        _ url: URL,
        temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        fileManager: FileManager = .default
    ) {
        guard isManagedTemporaryExport(url, temporaryDirectory: temporaryDirectory) else { return }
        try? fileManager.removeItem(at: url)
    }

    @discardableResult
    public static func sweepOrphanedRecordings(
        in temporaryDirectory: URL = FileManager.default.temporaryDirectory,
        preserving: Set<URL> = [],
        fileManager: FileManager = .default
    ) -> Int {
        let preserved = Set(preserving.map(canonicalURL))
        guard let entries = try? fileManager.contentsOfDirectory(
            at: temporaryDirectory,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsSubdirectoryDescendants]
        ) else {
            return 0
        }

        var removed = 0
        for entry in entries {
            let candidate = canonicalURL(entry)
            guard !preserved.contains(candidate),
                  isManagedTemporaryVideo(candidate, temporaryDirectory: temporaryDirectory)
            else {
                continue
            }
            if (try? fileManager.removeItem(at: candidate)) != nil {
                removed += 1
            }
        }
        return removed
    }

    private static func canonicalURL(_ url: URL) -> URL {
        url.resolvingSymlinksInPath().standardizedFileURL
    }
}
