import Foundation
#if canImport(CoreGraphics) && canImport(CoreText)
import CoreGraphics
import CoreText
#endif

enum PDFWriter {
    static func make(title: String, meta: String, body: String) -> Data {
        #if canImport(CoreGraphics) && canImport(CoreText)
        if let rendered = renderCoreText(title: title, meta: meta, body: body) {
            return rendered
        }
        #endif
        return makePureSwift(title: title, meta: meta, body: body)
    }

    static func makePureSwift(title: String, meta: String, body: String) -> Data {
        let wrappedBody = wrap(body, columns: 85)
        let pages = paginate(title: title, meta: meta, body: wrappedBody)
        return render(pages, title: title.isEmpty ? "wtrgt" : title)
    }

    private struct StyledLine {
        var text: String
        var fontSize: Double
        var leading: Double
    }

    private static let pageWidth = 612.0
    private static let pageHeight = 792.0
    private static let margin = 54.0

    #if canImport(CoreGraphics) && canImport(CoreText)
    private static func renderCoreText(title: String, meta: String, body: String) -> Data? {
        let data = NSMutableData()
        guard let consumer = CGDataConsumer(data: data as CFMutableData) else { return nil }

        let resolvedTitle = title.isEmpty ? "wtrgt" : title
        var mediaBox = CGRect(x: 0, y: 0, width: pageWidth, height: pageHeight)
        let info: CFDictionary = [
            kCGPDFContextTitle: resolvedTitle as CFString,
            kCGPDFContextCreator: "wtrgt" as CFString,
        ] as CFDictionary
        guard let context = CGContext(consumer: consumer, mediaBox: &mediaBox, info) else {
            return nil
        }

        let document = buildAttributedDocument(title: resolvedTitle, meta: meta, body: body)
        let framesetter = CTFramesetterCreateWithAttributedString(document as CFAttributedString)
        let textRect = CGRect(
            x: margin,
            y: margin,
            width: pageWidth - margin * 2,
            height: pageHeight - margin * 2
        )
        let framePath = CGPath(rect: textRect, transform: nil)
        let totalLength = document.length
        var location = 0

        repeat {
            context.beginPDFPage(nil)
            context.textMatrix = .identity
            let frame = CTFramesetterCreateFrame(
                framesetter,
                CFRange(location: location, length: 0),
                framePath,
                nil
            )
            CTFrameDraw(frame, context)
            context.endPDFPage()

            let visible = CTFrameGetVisibleStringRange(frame)
            guard visible.length > 0 else { break }
            location += visible.length
        } while location < totalLength

        context.closePDF()
        return data as Data
    }

    private static func buildAttributedDocument(
        title: String,
        meta: String,
        body: String
    ) -> NSAttributedString {
        let result = NSMutableAttributedString()
        let titleFont = CTFontCreateWithName("Helvetica-Bold" as CFString, 18, nil)
        let metaFont = CTFontCreateWithName("Helvetica" as CFString, 10, nil)
        let bodyFont = CTFontCreateWithName("Helvetica" as CFString, 11, nil)
        let textColor = CGColor(gray: 0, alpha: 1)
        let metaColor = CGColor(gray: 0.35, alpha: 1)

        let titleAttrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(rawValue: kCTFontAttributeName as String): titleFont,
            NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): textColor,
            NSAttributedString.Key(rawValue: kCTParagraphStyleAttributeName as String): paragraphStyle(
                lineSpacing: 4,
                spacingAfter: 6
            ),
        ]
        let metaAttrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(rawValue: kCTFontAttributeName as String): metaFont,
            NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): metaColor,
            NSAttributedString.Key(rawValue: kCTParagraphStyleAttributeName as String): paragraphStyle(
                lineSpacing: 3,
                spacingAfter: 12
            ),
        ]
        let bodyAttrs: [NSAttributedString.Key: Any] = [
            NSAttributedString.Key(rawValue: kCTFontAttributeName as String): bodyFont,
            NSAttributedString.Key(rawValue: kCTForegroundColorAttributeName as String): textColor,
            NSAttributedString.Key(rawValue: kCTParagraphStyleAttributeName as String): paragraphStyle(
                lineSpacing: 3,
                spacingAfter: 0
            ),
        ]

        result.append(NSAttributedString(string: "\(title)\n", attributes: titleAttrs))
        if !meta.isEmpty {
            result.append(NSAttributedString(string: "\(meta)\n", attributes: metaAttrs))
        }
        if !body.isEmpty {
            result.append(NSAttributedString(string: body, attributes: bodyAttrs))
        }
        return result
    }

    private static func paragraphStyle(lineSpacing: CGFloat, spacingAfter: CGFloat) -> CTParagraphStyle {
        var lineSpacingValue = lineSpacing
        var spacingAfterValue = spacingAfter
        return withUnsafePointer(to: &lineSpacingValue) { linePtr in
            withUnsafePointer(to: &spacingAfterValue) { afterPtr in
                let settings = [
                    CTParagraphStyleSetting(
                        spec: .lineSpacingAdjustment,
                        valueSize: MemoryLayout<CGFloat>.size,
                        value: linePtr
                    ),
                    CTParagraphStyleSetting(
                        spec: .paragraphSpacing,
                        valueSize: MemoryLayout<CGFloat>.size,
                        value: afterPtr
                    ),
                ]
                return CTParagraphStyleCreate(settings, settings.count)
            }
        }
    }
    #endif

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
        for line in body {
            add(StyledLine(text: line, fontSize: 11, leading: 14))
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

    private static func render(_ pages: [[StyledLine]], title: String) -> Data {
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
        append("<< /Title ")
        data.append(pdfTextString(title))
        append(" /Producer ")
        data.append(pdfTextString("wtrgt"))
        append(" /Creator ")
        data.append(pdfTextString("wtrgt"))
        append(" >>\n")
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
            if isPureWinAnsi(line.text) {
                commands.append(pdfLiteral(line.text))
                commands.append(Data(" Tj\n".utf8))
            } else {
                commands.append(Data("/Span << /ActualText ".utf8))
                commands.append(utf16BEHex(line.text))
                commands.append(Data(" >> BDC\n".utf8))
                commands.append(pdfLiteral(line.text))
                commands.append(Data(" Tj\nEMC\n".utf8))
            }
        }
        commands.append(Data("ET".utf8))
        return commands
    }

    private static func int(_ value: Double) -> String {
        String(Int(value.rounded()))
    }

    /// Parenthesized WinAnsi literal. NFC-normalizes first and uses WinAnsi/decomposed fallbacks
    /// instead of mapping non-WinAnsi characters to `?`.
    static func pdfLiteral(_ text: String) -> Data {
        let normalized = text.precomposedStringWithCanonicalMapping
        var bytes: [UInt8] = [0x28]
        for character in normalized {
            for encoded in winAnsiBytes(for: character) {
                appendEscaped(encoded, to: &bytes)
            }
        }
        bytes.append(0x29)
        return Data(bytes)
    }

    /// PDF 1.4 text string: WinAnsi literal when lossless, otherwise UTF-16BE hex string with BOM.
    static func pdfTextString(_ text: String) -> Data {
        if isPureWinAnsi(text) {
            return pdfLiteral(text)
        }
        return utf16BEHex(text)
    }

    /// PDF UTF-16BE hex string with BOM (`<FEFF...>`) preserving all Unicode scalars losslessly.
    static func utf16BEHex(_ text: String) -> Data {
        let hexDigits: [UInt8] = Array("0123456789ABCDEF".utf8)
        var bytes: [UInt8] = [0x3C, 0x46, 0x45, 0x46, 0x46] // "<FEFF"
        bytes.reserveCapacity(6 + text.utf16.count * 4)
        for unit in text.utf16 {
            bytes.append(hexDigits[Int((unit >> 12) & 0xF)])
            bytes.append(hexDigits[Int((unit >> 8) & 0xF)])
            bytes.append(hexDigits[Int((unit >> 4) & 0xF)])
            bytes.append(hexDigits[Int(unit & 0xF)])
        }
        bytes.append(0x3E) // ">"
        return Data(bytes)
    }

    private static func appendEscaped(_ byte: UInt8, to bytes: inout [UInt8]) {
        switch byte {
        case 0x5C, 0x28, 0x29:
            bytes.append(0x5C)
            bytes.append(byte)
        case 0x0A:
            bytes.append(contentsOf: [0x5C, 0x6E])
        case 0x0D:
            bytes.append(contentsOf: [0x5C, 0x72])
        default:
            if byte >= 32 {
                bytes.append(byte)
            }
        }
    }

    private static func isPureWinAnsi(_ text: String) -> Bool {
        let normalized = text.precomposedStringWithCanonicalMapping
        for character in normalized {
            guard character.unicodeScalars.count == 1,
                  let scalar = character.unicodeScalars.first,
                  winAnsiByte(for: scalar) != nil
            else {
                return false
            }
        }
        return true
    }

    private static func winAnsiBytes(for character: Character) -> [UInt8] {
        if character.unicodeScalars.count == 1,
           let scalar = character.unicodeScalars.first,
           let exact = winAnsiByte(for: scalar)
        {
            return [exact]
        }

        if let mapped = asciiFallback(for: character) {
            return Array(mapped.utf8)
        }

        let decomposed = String(character).decomposedStringWithCompatibilityMapping
        var fallback: [UInt8] = []
        for scalar in decomposed.unicodeScalars {
            if scalar.properties.generalCategory == .nonspacingMark {
                continue
            }
            if let byte = winAnsiByte(for: scalar) {
                fallback.append(byte)
            }
        }
        return fallback
    }

    private static func asciiFallback(for character: Character) -> String? {
        guard character.unicodeScalars.count == 1, let scalar = character.unicodeScalars.first else {
            return nil
        }
        switch scalar.value {
        case 0x0141: return "L"
        case 0x0142: return "l"
        case 0x0110: return "D"
        case 0x0111: return "d"
        case 0x0131: return "i"
        case 0x2190: return "<-"
        case 0x2192: return "->"
        case 0x2194: return "<->"
        case 0x2212: return "-"
        case 0x2260: return "!="
        case 0x2264: return "<="
        case 0x2265: return ">="
        case 0x2248: return "~="
        case 0x221E: return "inf"
        case 0x2713, 0x2714: return "[x]"
        case 0x2717, 0x2718: return "[ ]"
        default: return nil
        }
    }

    private static func winAnsiByte(for scalar: UnicodeScalar) -> UInt8? {
        let value = scalar.value
        if value == 0x0A || value == 0x0D { return UInt8(value) }
        if value >= 32 && value <= 126 { return UInt8(value) }
        if value >= 160 && value <= 255 { return UInt8(value) }
        switch value {
        case 0x20AC: return 0x80 // €
        case 0x201A: return 0x82 // ‚
        case 0x0192: return 0x83 // ƒ
        case 0x201E: return 0x84 // „
        case 0x2026: return 0x85 // …
        case 0x2020: return 0x86 // †
        case 0x2021: return 0x87 // ‡
        case 0x02C6: return 0x88 // ˆ
        case 0x2030: return 0x89 // ‰
        case 0x0160: return 0x8A // Š
        case 0x2039: return 0x8B // ‹
        case 0x0152: return 0x8C // Œ
        case 0x017D: return 0x8E // Ž
        case 0x2018: return 0x91 // ‘
        case 0x2019: return 0x92 // ’
        case 0x201C: return 0x93 // “
        case 0x201D: return 0x94 // ”
        case 0x2022: return 0x95 // •
        case 0x2013: return 0x96 // –
        case 0x2014: return 0x97 // —
        case 0x02DC: return 0x98 // ˜
        case 0x2122: return 0x99 // ™
        case 0x0161: return 0x9A // š
        case 0x203A: return 0x9B // ›
        case 0x0153: return 0x9C // œ
        case 0x017E: return 0x9E // ž
        case 0x0178: return 0x9F // Ÿ
        default: return nil
        }
    }
}
