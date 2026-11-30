import Foundation

public enum ReadingOrder {
    /// Orders blocks top-to-bottom. When a wide vertical gap splits the page
    /// into two columns, the left column is read completely before the right.
    public static func arrange(_ blocks: [TextBlock], columnGap: Double = 0.12) -> Transcript {
        guard !blocks.isEmpty else { return .empty }
        let columns = columns(of: blocks, gap: columnGap)
        var ordered: [TextBlock] = []
        var lines: [String] = []
        var plainSections: [String] = []

        for column in columns where !column.isEmpty {
            var section: [String] = []
            var previousBottom: Double?
            var previousHeight = 0.04
            for group in groupLines(column) {
                let sorted = group.sorted { $0.bounds.x < $1.bounds.x }
                let top = sorted.map(\.bounds.y).min() ?? 0
                let bottom = sorted.map(\.bounds.maxY).max() ?? top
                let height = max(0.01, bottom - top)
                if let previousBottom, top - previousBottom > max(0.04, previousHeight * 2) {
                    section.append("")
                }
                let text = sorted.map(\.text).joined(separator: " ")
                section.append(text)
                lines.append(text)
                for block in sorted {
                    var placed = block
                    placed.readingIndex = ordered.count
                    ordered.append(placed)
                }
                previousBottom = bottom
                previousHeight = height
            }
            if !section.isEmpty {
                plainSections.append(section.joined(separator: "\n"))
            }
        }

        return Transcript(
            blocks: ordered,
            lines: lines,
            plainText: plainSections.joined(separator: "\n\n"),
            averageConfidence: Transcript.weightedConfidence(ordered)
        )
    }

    private static func columns(of blocks: [TextBlock], gap: Double) -> [[TextBlock]] {
        guard blocks.count >= 4 else { return [blocks] }
        let sorted = blocks.sorted { lhs, rhs in
            if abs(lhs.bounds.midX - rhs.bounds.midX) > 0.001 {
                return lhs.bounds.midX < rhs.bounds.midX
            }
            return lhs.bounds.y < rhs.bounds.y
        }
        var bestIndex: Int?
        var bestOpening = 0.0
        for index in 0..<(sorted.count - 1) {
            let opening = sorted[index + 1].bounds.x - sorted[index].bounds.maxX
            let leftCount = index + 1
            let rightCount = sorted.count - leftCount
            guard opening >= gap, leftCount >= 2, rightCount >= 2 else { continue }
            let boundary = (sorted[index].bounds.maxX + sorted[index + 1].bounds.x) / 2
            guard boundary > 0.28, boundary < 0.72 else { continue }
            if bestIndex == nil || opening > bestOpening {
                bestOpening = opening
                bestIndex = index
            }
        }
        guard let bestIndex else { return [blocks] }
        return [
            Array(sorted.prefix(bestIndex + 1)),
            Array(sorted.suffix(from: bestIndex + 1)),
        ]
    }

    private static func groupLines(_ blocks: [TextBlock]) -> [[TextBlock]] {
        let sorted = blocks.sorted { lhs, rhs in
            if abs(lhs.bounds.midY - rhs.bounds.midY) > 0.001 {
                return lhs.bounds.midY < rhs.bounds.midY
            }
            return lhs.bounds.x < rhs.bounds.x
        }
        var lines: [[TextBlock]] = []
        for block in sorted {
            if let last = lines.last, belongs(block, to: last) {
                lines[lines.count - 1].append(block)
            } else {
                lines.append([block])
            }
        }
        return lines
    }

    private static func belongs(_ block: TextBlock, to line: [TextBlock]) -> Bool {
        let mid = line.map(\.bounds.midY).reduce(0, +) / Double(line.count)
        let typical = (line.map(\.bounds.height).reduce(0, +) + block.bounds.height) / Double(line.count + 1)
        return abs(block.bounds.midY - mid) <= max(0.012, typical * 0.65)
    }
}
