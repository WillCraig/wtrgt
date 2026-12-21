import Foundation

public struct TableGrid: Equatable, Hashable, Sendable, Codable {
    public var rows: [[String]]

    public init(rows: [[String]]) {
        self.rows = rows
    }

    /// Number of cells that contain recognized text.
    public var filledCellCount: Int {
        rows.flatMap { $0 }.filter { !TextSimilarity.normalize($0).isEmpty }.count
    }

    /// Normalized cells in reading order, empty cells omitted.
    public var normalizedCells: [String] {
        rows.flatMap { $0 }
            .map { TextSimilarity.normalize($0) }
            .filter { !$0.isEmpty }
    }

    /// Stable identity for a grid independent of spacing, case, and punctuation.
    public var normalizedSignature: String {
        rows.map { row in
            row.map { TextSimilarity.normalize($0) }
                .filter { !$0.isEmpty }
                .joined(separator: "|")
        }
        .filter { !$0.isEmpty }
        .joined(separator: "\n")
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

    /// Collapses tables that describe the same grid, keeping the richest one.
    public static func deduplicated(_ tables: [TableGrid], limit: Int = 40) -> [TableGrid] {
        var result: [TableGrid] = []
        for table in tables {
            let signature = table.normalizedSignature
            guard !signature.isEmpty else { continue }
            if let index = result.firstIndex(where: { isSameTable($0, table) }) {
                if isRicher(table, than: result[index]) {
                    result[index] = table
                }
            } else {
                result.append(table)
            }
            if result.count > limit {
                // Keep the richest tables rather than the oldest checkpoints.
                result.sort { $0.filledCellCount > $1.filledCellCount }
                result.removeLast(result.count - limit)
            }
        }
        return result
    }

    static func isSameTable(_ lhs: TableGrid, _ rhs: TableGrid) -> Bool {
        if lhs.normalizedSignature == rhs.normalizedSignature { return true }
        let left = lhs.normalizedCells
        let right = rhs.normalizedCells
        guard !left.isEmpty, !right.isEmpty else { return false }
        let matched = left.filter { leftCell in
            right.contains { TextSimilarity.cellsMatch(leftCell, $0) }
        }.count
        let smaller = min(left.count, right.count)
        let larger = max(left.count, right.count)
        guard Double(matched) / Double(smaller) >= 0.8 else { return false }
        return Double(matched) / Double(larger) >= 0.6
    }

    private static func isRicher(_ candidate: TableGrid, than existing: TableGrid) -> Bool {
        if candidate.filledCellCount != existing.filledCellCount {
            return candidate.filledCellCount > existing.filledCellCount
        }
        if candidate.rows.count != existing.rows.count {
            return candidate.rows.count > existing.rows.count
        }
        let candidateWidth = candidate.rows.map(\.count).max() ?? 0
        let existingWidth = existing.rows.map(\.count).max() ?? 0
        return candidateWidth > existingWidth
    }
}

public enum TranscriptAssembly {
    /// Appends a markdown table when its cells are not already in the body or
    /// in a table already appended. Tables are deduplicated first and cells are
    /// matched by normalized token overlap, not exact substring.
    public static func appendingNovelTables(body: String, tables: [TableGrid]) -> String {
        var result = body
        var normalizedResult = TextSimilarity.normalize(result)
        var resultTokens = Set(normalizedResult.split(separator: " ").map(String.init))
        for table in TableMarkdown.deduplicated(tables) {
            let rendered = TableMarkdown.render(table)
            guard !rendered.isEmpty else { continue }
            let cells = table.normalizedCells
            let novel = cells.filter { cell in
                !isPresent(cell, in: normalizedResult, tokens: resultTokens)
            }
            if !cells.isEmpty && novel.count * 2 <= cells.count {
                continue
            }
            if !result.isEmpty {
                result += "\n\n"
            }
            result += rendered
            normalizedResult = TextSimilarity.normalize(result)
            resultTokens = Set(normalizedResult.split(separator: " ").map(String.init))
        }
        return result
    }

    private static func isPresent(
        _ normalizedCell: String,
        in normalizedText: String,
        tokens: Set<String>
    ) -> Bool {
        if normalizedText.contains(normalizedCell) { return true }
        let cellTokens = normalizedCell.split(separator: " ").map(String.init)
        guard !cellTokens.isEmpty else { return true }
        let matched = cellTokens.filter { tokens.contains($0) }.count
        return Double(matched) / Double(cellTokens.count) >= 0.8
    }
}
