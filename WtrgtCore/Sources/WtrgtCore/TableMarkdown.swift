import Foundation

public struct TableGrid: Equatable, Hashable, Sendable, Codable {
    public var rows: [[String]]

    public init(rows: [[String]]) {
        self.rows = rows
    }
}

public enum TableMarkdown {
    public static func render(_ table: TableGrid) -> String {
        let rows = table.rows.filter { row in
            row.contains { !TextSimilarity.normalize($0).isEmpty }
        }
        guard let header = rows.first, !header.isEmpty else { return "" }
        let width = max(header.count, rows.map(\.count).max() ?? 0)
        guard width > 0 else { return "" }

        func cells(_ row: [String]) -> [String] {
            var copy = row.map { cell in
                cell
                    .replacingOccurrences(of: "\n", with: " ")
                    .replacingOccurrences(of: "|", with: "\\|")
                    .trimmingCharacters(in: .whitespacesAndNewlines)
            }
            if copy.count < width {
                copy.append(contentsOf: Array(repeating: "", count: width - copy.count))
            }
            return Array(copy.prefix(width))
        }

        var lines = ["| " + cells(header).joined(separator: " | ") + " |"]
        lines.append("| " + Array(repeating: "---", count: width).joined(separator: " | ") + " |")
        for row in rows.dropFirst() {
            lines.append("| " + cells(row).joined(separator: " | ") + " |")
        }
        return lines.joined(separator: "\n")
    }
}

public enum TranscriptAssembly {
    /// Appends a markdown table when its cells are not already in the body.
    public static func appendingNovelTables(body: String, tables: [TableGrid]) -> String {
        var result = body
        let normalizedBody = TextSimilarity.normalize(body)
        for table in tables {
            let rendered = TableMarkdown.render(table)
            guard !rendered.isEmpty else { continue }
            let cells = table.rows
                .flatMap { $0 }
                .map { TextSimilarity.normalize($0) }
                .filter { !$0.isEmpty }
            let novel = cells.filter { !normalizedBody.contains($0) }
            if !cells.isEmpty && novel.count * 2 <= cells.count {
                continue
            }
            if !result.isEmpty {
                result += "\n\n"
            }
            result += rendered
        }
        return result
    }
}
