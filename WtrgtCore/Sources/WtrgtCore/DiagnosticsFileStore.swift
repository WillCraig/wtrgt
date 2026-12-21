import Foundation

public struct DiagnosticsEntry: Equatable, Sendable, Codable {
    public var id: String
    public var kind: String
    public var receivedAt: Date
    public var fileName: String
    public var byteCount: Int

    public init(id: String, kind: String, receivedAt: Date, fileName: String, byteCount: Int) {
        self.id = id
        self.kind = kind
        self.receivedAt = receivedAt
        self.fileName = fileName
        self.byteCount = byteCount
    }
}

/// Persists MetricKit payload JSON on device. Nothing here uploads; export
/// produces a single local JSON file for the share sheet.
public enum DiagnosticsFileStore {
    public static let folderName = "Diagnostics"

    public static func directory(root: URL? = nil) throws -> URL {
        let base: URL
        if let root {
            base = root
        } else {
            base = try FileManager.default.url(
                for: .applicationSupportDirectory,
                in: .userDomainMask,
                appropriateFor: nil,
                create: true
            )
        }
        let directory = base.appendingPathComponent(folderName, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        return directory
    }

    @discardableResult
    public static func save(
        kind: String,
        json: Data,
        at date: Date = .now,
        root: URL? = nil
    ) throws -> DiagnosticsEntry {
        let directory = try directory(root: root)
        let stamp = Int(date.timeIntervalSince1970 * 1000)
        let fileName = "\(kind)-\(stamp)-\(UUID().uuidString.prefix(8)).json"
        let url = directory.appendingPathComponent(fileName)
        try json.write(to: url, options: .atomic)
        return DiagnosticsEntry(
            id: fileName,
            kind: kind,
            receivedAt: date,
            fileName: fileName,
            byteCount: json.count
        )
    }

    public static func entries(root: URL? = nil) -> [DiagnosticsEntry] {
        guard let directory = try? directory(root: root),
              let urls = try? FileManager.default.contentsOfDirectory(
                  at: directory,
                  includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
                  options: [.skipsHiddenFiles]
              ) else { return [] }
        return urls
            .filter { $0.pathExtension.lowercased() == "json" }
            .compactMap { url -> DiagnosticsEntry? in
                let values = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
                let name = url.lastPathComponent
                let kind = name.hasPrefix("diagnostic") ? "diagnostic" : "metric"
                return DiagnosticsEntry(
                    id: name,
                    kind: kind,
                    receivedAt: values?.contentModificationDate ?? .distantPast,
                    fileName: name,
                    byteCount: values?.fileSize ?? 0
                )
            }
            .sorted { $0.receivedAt > $1.receivedAt }
    }

    public static func combinedJSON(root: URL? = nil) throws -> Data {
        let directory = try directory(root: root)
        let items = entries(root: root)
        var payloads: [[String: Any]] = []
        for item in items {
            let url = directory.appendingPathComponent(item.fileName)
            let data = try Data(contentsOf: url)
            let body: Any = (try? JSONSerialization.jsonObject(with: data)) ?? String(decoding: data, as: UTF8.self)
            payloads.append([
                "kind": item.kind,
                "receivedAt": ISO8601DateFormatter().string(from: item.receivedAt),
                "fileName": item.fileName,
                "payload": body,
            ])
        }
        let document: [String: Any] = [
            "exportedAt": ISO8601DateFormatter().string(from: .now),
            "payloads": payloads,
        ]
        return try JSONSerialization.data(withJSONObject: document, options: [.prettyPrinted, .sortedKeys])
    }

    public static func removeAll(root: URL? = nil) {
        guard let directory = try? directory(root: root),
              let urls = try? FileManager.default.contentsOfDirectory(
                  at: directory,
                  includingPropertiesForKeys: nil
              ) else { return }
        for url in urls {
            try? FileManager.default.removeItem(at: url)
        }
    }
}
