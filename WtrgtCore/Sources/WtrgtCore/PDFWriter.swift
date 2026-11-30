import Foundation

enum PDFWriter {
    static func make(title: String, meta: String, body: String) -> Data {
        let wrappedBody = wrap(body, columns: 85)
        let pages = paginate(title: title, meta: meta, body: wrappedBody)
        return render(pages)
    }

    private struct StyledLine {
        var text: String
        var fontSize: Double
        var leading: Double
    }

    private static let pageWidth = 612.0
    private static let pageHeight = 792.0
    private static let margin = 54.0

    private static func paginate(title: String, meta: String, body: [String]) -> [[StyledLine]] {
        var pages: [[StyledLine]] = []
        var current: [StyledLine] = []
        var used = 0.0
        let limit = pageHeight - margin * 2

        func flush() {
            pages.append(current)
            current = []
            used = 0
        }

        func add(_ line: StyledLine) {
            if used + line.leading > limit, !current.isEmpty {
                flush()
            }
            current.append(line)
            used += line.leading
        }

        for line in wrap(title.isEmpty ? "wtrgt" : title, columns: 42) {
            add(StyledLine(text: line, fontSize: 18, leading: 24))
        }
        add(StyledLine(text: meta, fontSize: 10, leading: 18))
        add(StyledLine(text: "", fontSize: 11, leading: 10))
        var written = 0
        for line in body {
            if pages.count >= 39 && current.count > 40 {
                add(StyledLine(text: "[truncated]", fontSize: 11, leading: 14))
                break
            }
            add(StyledLine(text: line, fontSize: 11, leading: 14))
            written += 1
            if written > 4000 { break }
        }
        if current.isEmpty && pages.isEmpty {
            current.append(StyledLine(text: title.isEmpty ? "wtrgt" : title, fontSize: 18, leading: 24))
        }
        if !current.isEmpty {
            pages.append(current)
        }
        return pages
    }

    private static func wrap(_ text: String, columns: Int) -> [String] {
        guard columns > 1 else { return [text] }
        var lines: [String] = []
        let paragraphs = text.split(separator: "\n", omittingEmptySubsequences: false)
        for paragraph in paragraphs {
            if paragraph.isEmpty {
                lines.append("")
                continue
            }
            var rest = String(paragraph)
            while rest.count > columns {
                let splitIndex = rest.index(rest.startIndex, offsetBy: columns)
                let head = rest[..<splitIndex]
                if let space = head.lastIndex(of: " "), space > rest.startIndex {
                    lines.append(String(rest[..<space]))
                    rest = String(rest[rest.index(after: space)...])
                } else {
                    lines.append(String(head))
                    rest = String(rest[splitIndex...])
                }
            }
            lines.append(rest)
        }
        return lines
    }

    private static func render(_ pages: [[StyledLine]]) -> Data {
        var data = Data()
        func append(_ string: String) {
            data.append(Data(string.utf8))
        }
        append("%PDF-1.4\n")
        append("%\u{00E2}\u{00E3}\u{00CF}\u{00D3}\n")

        let pageCount = pages.count
        let fontObject = 3
        let infoObject = 4
        func pageObject(_ index: Int) -> Int { 5 + index * 2 }
        func contentObject(_ index: Int) -> Int { 6 + index * 2 }
        let objectCount = 4 + pageCount * 2

        var offsets = Array(repeating: 0, count: objectCount + 1)

        func beginObject(_ number: Int) {
            offsets[number] = data.count
            append("\(number) 0 obj\n")
        }
        func endObject() {
            append("endobj\n")
        }

        let kids = (0..<pageCount).map { "\(pageObject($0)) 0 R" }.joined(separator: " ")
        beginObject(1)
        append("<< /Type /Catalog /Pages 2 0 R >>\n")
        endObject()

        beginObject(2)
        append("<< /Type /Pages /Count \(pageCount) /Kids [\(kids)] >>\n")
        endObject()

        beginObject(fontObject)
        append("<< /Type /Font /Subtype /Type1 /BaseFont /Helvetica /Encoding /WinAnsiEncoding >>\n")
        endObject()

        beginObject(infoObject)
        append("<< /Title \(pdfString("wtrgt")) /Producer \(pdfString("wtrgt")) /Creator \(pdfString("wtrgt")) >>\n")
        endObject()

        for index in 0..<pageCount {
            let streamData = contentStream(pages[index])
            beginObject(pageObject(index))
            append(
                "<< /Type /Page /Parent 2 0 R /MediaBox [0 0 \(int(pageWidth)) \(int(pageHeight))] /Contents \(contentObject(index)) 0 R /Resources << /Font << /F1 \(fontObject) 0 R >> >> >>\n"
            )
            endObject()
            beginObject(contentObject(index))
            append("<< /Length \(streamData.count) >>\nstream\n")
            data.append(streamData)
            append("\nendstream\n")
            endObject()
        }

        let xref = data.count
        append("xref\n")
        append("0 \(objectCount + 1)\n")
        append("0000000000 65535 f \n")
        for number in 1...objectCount {
            append(String(format: "%010d 00000 n \n", offsets[number]))
        }
        append("trailer\n")
        append("<< /Size \(objectCount + 1) /Root 1 0 R /Info \(infoObject) 0 R >>\n")
        append("startxref\n")
        append("\(xref)\n")
        append("%%EOF\n")
        return data
    }

    private static func contentStream(_ lines: [StyledLine]) -> Data {
        var commands = Data("BT\n".utf8)
        var cursorY = pageHeight - margin
        var currentSize = -1.0
        for line in lines {
            cursorY -= line.leading
            if abs(currentSize - line.fontSize) > 0.1 {
                commands.append(Data("/F1 \(int(line.fontSize)) Tf\n".utf8))
                currentSize = line.fontSize
            }
            commands.append(Data("1 0 0 1 \(int(margin)) \(int(cursorY)) Tm\n".utf8))
            commands.append(pdfLiteral(line.text))
            commands.append(Data(" Tj\n".utf8))
        }
        commands.append(Data("ET".utf8))
        return commands
    }

    private static func int(_ value: Double) -> String {
        String(Int(value.rounded()))
    }

    /// Parenthesized WinAnsi literal. Latin-1 letters pass through; anything else becomes `?`.
    static func pdfLiteral(_ text: String) -> Data {
        var bytes: [UInt8] = [0x28]
        for character in text {
            let encoded = winAnsi(character)
            switch encoded {
            case 0x5C, 0x28, 0x29:
                bytes.append(0x5C)
                bytes.append(encoded)
            case 0x0A:
                bytes.append(contentsOf: [0x5C, 0x6E])
            case 0x0D:
                bytes.append(contentsOf: [0x5C, 0x72])
            default:
                if encoded < 32 {
                    bytes.append(0x3F)
                } else {
                    bytes.append(encoded)
                }
            }
        }
        bytes.append(0x29)
        return Data(bytes)
    }

    private static func pdfString(_ text: String) -> String {
        String(decoding: pdfLiteral(text), as: UTF8.self)
    }

    private static func winAnsi(_ character: Character) -> UInt8 {
        guard let scalar = character.unicodeScalars.first, character.unicodeScalars.count == 1 else {
            return 0x3F
        }
        let value = scalar.value
        if value >= 32 && value <= 126 { return UInt8(value) }
        if value >= 160 && value <= 255 { return UInt8(value) }
        switch value {
        case 0x2013: return 0x96
        case 0x2014: return 0x97
        case 0x2018: return 0x91
        case 0x2019: return 0x92
        case 0x201C: return 0x93
        case 0x201D: return 0x94
        case 0x2022: return 0x95
        case 0x2026: return 0x85
        default: return 0x3F
        }
    }
}
