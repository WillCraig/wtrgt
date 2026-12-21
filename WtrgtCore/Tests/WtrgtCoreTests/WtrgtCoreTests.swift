import Foundation
#if canImport(PDFKit)
import PDFKit
#endif
import Testing
@testable import WtrgtCore

private func fragment(
    _ text: String,
    confidence: Double = 0.9,
    x: Double,
    y: Double,
    width: Double = 0.3,
    height: Double = 0.05,
    frame: Int,
    time: Double = 0
) -> TextFragment {
    TextFragment(
        text: text,
        confidence: confidence,
        bounds: NormalizedRect(x: x, y: y, width: width, height: height),
        frameIndex: frame,
        timestamp: time
    )
}

private func block(
    _ text: String,
    confidence: Double = 0.9,
    x: Double,
    y: Double,
    width: Double = 0.3,
    height: Double = 0.05
) -> TextBlock {
    TextBlock(
        text: text,
        confidence: confidence,
        bounds: NormalizedRect(x: x, y: y, width: width, height: height),
        frameIndexes: [0]
    )
}

@Suite("Text similarity")
struct TextSimilarityTests {
    @Test func foldsCasePunctuationAndDiacritics() {
        #expect(TextSimilarity.normalize("  Hello, WORLD! ") == "hello world")
        #expect(TextSimilarity.normalize("Café") == "cafe")
    }

    @Test func kittenToSittingIsThreeEdits() {
        let distance = TextSimilarity.levenshtein(Array("kitten"), Array("sitting"))
        #expect(distance == 3)
        #expect(abs(TextSimilarity.ratio("kitten", "sitting") - (1 - 3.0 / 7.0)) < 0.0001)
    }

    @Test func identicalAndEmptyRatios() {
        #expect(TextSimilarity.ratio("Hello", "hello") == 1)
        #expect(TextSimilarity.ratio("", "") == 1)
        #expect(TextSimilarity.ratio("Hello", "") == 0)
    }

    @Test func digitRunsStayDistinct() {
        #expect(TextSimilarity.digitTokens("Invoice 1042") == ["1042"])
        #expect(
            TextSimilarity.canBeSameReading("Invoice 1042", "Invoice 1043", threshold: 0.82) == false
        )
        #expect(TextSimilarity.canBeSameReading("Hello!", "hello", threshold: 0.82))
    }

    @Test func longStringsUseTokenOverlap() {
        let alpha = String(repeating: "alpha ", count: 200)
        let alsoAlpha = String(repeating: "alpha ", count: 200)
        let beta = String(repeating: "beta ", count: 200)
        #expect(TextSimilarity.ratio(alpha, alsoAlpha) > 0.99)
        #expect(TextSimilarity.ratio(alpha, beta) < 0.2)
    }
}

@Suite("Merging frames")
struct TextMergerTests {
    private let merger = TextMerger()

    @Test func emptyAndWhitespaceProduceNothing() {
        #expect(merger.merge([]).plainText.isEmpty)
        let blank = merger.merge([
            fragment("   ", x: 0.1, y: 0.1, frame: 0),
            fragment("\n\t", x: 0.1, y: 0.2, frame: 1),
        ])
        #expect(blank.blocks.isEmpty)
        #expect(blank.averageConfidence == 0)
    }

    @Test func repeatedFramesCollapseToOneReading() {
        let frames = (0..<5).map { index in
            fragment(
                index.isMultiple(of: 2) ? "Hello" : "hello!",
                confidence: index == 0 ? 0.99 : 0.7,
                x: 0.10 + Double(index) * 0.008,
                y: 0.20,
                frame: index,
                time: Double(index) * 0.4
            )
        }
        let transcript = merger.merge(frames)
        #expect(transcript.blocks.count == 1)
        #expect(transcript.blocks[0].text == "Hello")
        #expect(transcript.blocks[0].frameIndexes == [0, 1, 2, 3, 4])
        #expect(transcript.plainText == "Hello")
    }

    @Test func separateLinesSurviveCameraDrift() {
        var fragments: [TextFragment] = []
        for frame in 0..<4 {
            let shift = Double(frame) * 0.01
            fragments.append(fragment("Alpha", x: 0.10 + shift, y: 0.12, frame: frame))
            fragments.append(fragment("Beta", x: 0.10 + shift, y: 0.22, frame: frame))
        }
        let transcript = merger.merge(fragments.reversed())
        #expect(transcript.blocks.map(\.text) == ["Alpha", "Beta"])
        #expect(transcript.plainText == "Alpha\nBeta")
    }

    @Test func sameLineReadsLeftToRight() {
        let transcript = merger.merge([
            fragment("world", x: 0.40, y: 0.205, width: 0.18, height: 0.04, frame: 0),
            fragment("Hello", x: 0.10, y: 0.20, width: 0.18, height: 0.04, frame: 0),
        ])
        #expect(transcript.plainText == "Hello world")
        #expect(transcript.blocks.map(\.readingIndex) == [0, 1])
    }

    @Test func glyphConfusionAtOneRegionKeepsHigherConfidence() {
        let transcript = merger.merge([
            fragment("Introduction", confidence: 0.55, x: 0.12, y: 0.15, width: 0.4, frame: 0),
            fragment("lntroduction", confidence: 0.96, x: 0.12, y: 0.15, width: 0.4, frame: 1),
        ])
        #expect(transcript.blocks.count == 1)
        #expect(transcript.blocks[0].text == "lntroduction")
    }

    @Test func differingDigitsAtTheSamePlaceAreBothKept() {
        let transcript = merger.merge([
            fragment("Invoice 1042", confidence: 0.4, x: 0.12, y: 0.2, width: 0.5, frame: 0),
            fragment("Invoice 1043", confidence: 0.95, x: 0.12, y: 0.2, width: 0.5, frame: 1),
        ])
        #expect(transcript.blocks.map(\.text).sorted() == ["Invoice 1042", "Invoice 1043"])
    }

    @Test func roundTripsThroughJSON() throws {
        let transcript = merger.merge([
            fragment("North gate", x: 0.1, y: 0.1, frame: 2, time: 1.5),
        ])
        let data = try JSONEncoder().encode(transcript)
        let decoded = try JSONDecoder().decode(Transcript.self, from: data)
        #expect(decoded == transcript)
    }

    @Test func incrementalMergerMatchesFullMergeAcrossFrames() {
        var frames: [[TextFragment]] = []
        for frame in 0..<24 {
            let shift = Double(frame) * 0.003
            var items = [
                fragment("Invoice 1042", confidence: 0.80 + Double(frame % 5) * 0.03, x: 0.10 + shift, y: 0.12, width: 0.4, frame: frame),
                fragment("Bolts M8 x 40", confidence: 0.9, x: 0.10 + shift, y: 0.22, width: 0.45, frame: frame),
                fragment("Total 40", confidence: 0.95, x: 0.10 + shift, y: 0.32, width: 0.3, frame: frame),
            ]
            if frame.isMultiple(of: 6) {
                items.append(fragment("Right column note", x: 0.62, y: 0.22, width: 0.3, frame: frame))
            }
            frames.append(items)
        }
        let all = frames.flatMap { $0 }
        let expected = merger.merge(all)
        var incremental = IncrementalTextMerger()
        var actual = Transcript.empty
        for frame in frames {
            actual = incremental.absorb(frame)
        }
        #expect(actual.plainText == expected.plainText)
        #expect(actual.blocks.map(\.text) == expected.blocks.map(\.text))
        #expect(actual.blocks.map(\.frameIndexes) == expected.blocks.map(\.frameIndexes))
        #expect(abs(actual.averageConfidence - expected.averageConfidence) < 0.0001)
    }

    @Test func incrementalMergerProcessesOnlyNewFragmentsOnLongHistory() {
        // 480 fragments is the live capture history cap. Full merge repeats
        // work proportional to the whole history on every frame; incremental
        // absorption touches each fragment once.
        var frames: [[TextFragment]] = []
        for frame in 0..<20 {
            var items: [TextFragment] = []
            for line in 0..<24 {
                items.append(
                    fragment(
                        "Line \(line) reading \(line * 100 + frame % 7)",
                        x: 0.08 + Double(frame) * 0.001,
                        y: 0.02 + Double(line) * 0.04,
                        width: 0.5,
                        frame: frame
                    )
                )
            }
            frames.append(items)
        }
        let all = frames.flatMap { $0 }
        #expect(all.count == 480)

        var incremental = IncrementalTextMerger()
        for frame in frames {
            _ = incremental.absorb(frame)
        }
        let transcript = incremental.transcript()
        #expect(incremental.processedFragmentCount == 480)
        // Re-running the full merge on every frame touches this many
        // fragments in total; incremental absorption touches each once.
        let fullRebuildWork = frames.enumerated().reduce(0) { partial, pair in
            partial + pair.element.count * (pair.offset + 1)
        }
        #expect(fullRebuildWork == 5040)
        #expect(incremental.processedFragmentCount == all.count)
        #expect(incremental.processedFragmentCount * 10 < fullRebuildWork)
        #expect(transcript.plainText == merger.merge(all).plainText)
    }
}

@Suite("Reading order")
struct ReadingOrderTests {
    @Test func shuffledLinesComeBackTopToBottom() {
        let transcript = ReadingOrder.arrange([
            block("Three", x: 0.1, y: 0.26),
            block("One", x: 0.1, y: 0.10),
            block("Two", x: 0.1, y: 0.18),
        ])
        #expect(transcript.plainText == "One\nTwo\nThree")
        #expect(transcript.lines == ["One", "Two", "Three"])
        #expect(transcript.blocks.map(\.readingIndex) == [0, 1, 2])
    }

    @Test func twoColumnsReadDownThenAcross() {
        let transcript = ReadingOrder.arrange([
            block("Delta", x: 0.62, y: 0.18, width: 0.28),
            block("Alpha", x: 0.05, y: 0.10, width: 0.28),
            block("Gamma", x: 0.62, y: 0.10, width: 0.28),
            block("Beta", x: 0.05, y: 0.18, width: 0.28),
        ])
        #expect(transcript.plainText == "Alpha\nBeta\n\nGamma\nDelta")
    }

    @Test func confidenceIsWeightedByLength() {
        let transcript = ReadingOrder.arrange([
            block("ab", confidence: 1, x: 0.1, y: 0.1, width: 0.2, height: 0.04),
            block("cdef", confidence: 0.5, x: 0.1, y: 0.2, width: 0.2, height: 0.04),
        ])
        #expect(abs(transcript.averageConfidence - (4.0 / 6.0)) < 0.0001)
    }
}

@Suite("Geometry")
struct AspectFillTests {
    @Test func centerOfAPortraitImageStaysCentered() {
        let mapped = AspectFill.map(
            normalizedTopLeft: NormalizedRect(x: 0.5, y: 0.5, width: 0, height: 0),
            imageWidth: 1000,
            imageHeight: 2000,
            viewWidth: 100,
            viewHeight: 100
        )
        #expect(abs(mapped.x - 50) < 0.001)
        #expect(abs(mapped.y - 50) < 0.001)
    }

    @Test func cropsTheTopOfATallImage() {
        let mapped = AspectFill.map(
            normalizedTopLeft: NormalizedRect(x: 0, y: 0, width: 0.1, height: 0.1),
            imageWidth: 1000,
            imageHeight: 2000,
            viewWidth: 100,
            viewHeight: 100
        )
        #expect(abs(mapped.x - 0) < 0.001)
        #expect(abs(mapped.y - (-50)) < 0.001)
        #expect(abs(mapped.width - 10) < 0.001)
        #expect(abs(mapped.height - 20) < 0.001)
    }

    @Test func zeroViewIsEmpty() {
        let mapped = AspectFill.map(
            normalizedTopLeft: NormalizedRect(x: 0.2, y: 0.2, width: 0.2, height: 0.2),
            imageWidth: 100,
            imageHeight: 100,
            viewWidth: 0,
            viewHeight: 40
        )
        #expect(mapped == MappedRect(x: 0, y: 0, width: 0, height: 0))
    }

    @Test func identicalRectsHaveFullOverlap() {
        let rect = NormalizedRect(x: 0.1, y: 0.2, width: 0.3, height: 0.1)
        #expect(rect.intersectionOverUnion(rect) == 1)
        let beside = NormalizedRect(x: 0.5, y: 0.2, width: 0.3, height: 0.1)
        #expect(rect.intersectionOverUnion(beside) == 0)
    }
}

@Suite("Tables")
struct TableMarkdownTests {
    @Test func rendersAHeaderAndRows() {
        let markdown = TableMarkdown.render(
            TableGrid(rows: [
                ["Name", "Qty"],
                ["Bolts", "3"],
            ])
        )
        #expect(markdown == "| Name | Qty |\n| --- | --- |\n| Bolts | 3 |")
    }

    @Test func skipsATableAlreadyPresentInTheBody() {
        let table = TableGrid(rows: [["Name", "Qty"], ["Bolts", "3"]])
        let body = "Name Qty\nBolts 3"
        #expect(TranscriptAssembly.appendingNovelTables(body: body, tables: [table]) == body)
    }

    @Test func appendsATableWhoseCellsAreNew() {
        let table = TableGrid(rows: [["Name", "Qty"], ["Bolts", "3"]])
        let combined = TranscriptAssembly.appendingNovelTables(body: "Hello", tables: [table])
        #expect(combined.contains("Hello"))
        #expect(combined.contains("| Bolts | 3 |"))
    }

    @Test func repeatedTablesAreDeduplicatedAndAppendedOnce() {
        let table = TableGrid(rows: [["Name", "Qty"], ["Bolts", "3"]])
        let noisy = TableGrid(rows: [["Name", "Qty"], ["Bolts", "3"]])
        let combined = TranscriptAssembly.appendingNovelTables(
            body: "Hello",
            tables: [table, table, noisy, table]
        )
        let occurrences = combined.components(separatedBy: "| Bolts | 3 |").count - 1
        #expect(occurrences == 1)
    }

    @Test func dedupeKeepsTheRichestGrid() {
        let sparse = TableGrid(rows: [["Name", "Qty"], ["Bolts", "3"]])
        let rich = TableGrid(rows: [["Name", "Qty"], ["Bolts", "3"], ["Nuts", "5"]])
        let deduped = TableMarkdown.deduplicated([sparse, rich, sparse])
        #expect(deduped.count == 1)
        #expect(deduped.first?.rows.count == 3)
    }

    @Test func tableCellsAlreadyInBodyAreMatchedByTokensNotExactSubstring() {
        let table = TableGrid(rows: [["Part", "Qty"], ["M8-40", "3"]])
        // Body reads the hyphen as a space and splits the word differently.
        let body = "Part Qty\nM8 40 3"
        let combined = TranscriptAssembly.appendingNovelTables(body: body, tables: [table])
        #expect(combined == body)
    }

    @Test func secondNearDuplicateTableIsNotAppendedAfterFirst() {
        let first = TableGrid(rows: [["Name", "Qty"], ["Bolts", "3"]])
        let second = TableGrid(rows: [["Name", "Qty"], ["Bolts", "3"], ["Washers", "2"]])
        let combined = TranscriptAssembly.appendingNovelTables(body: "Hello", tables: [first, second])
        let occurrences = combined.components(separatedBy: "| Name | Qty |").count - 1
        #expect(occurrences == 1)
        #expect(combined.contains("| Washers | 2 |"))
    }
}

@Suite("Export")
struct ExportTests {
    private let scannedAt = Date(timeIntervalSince1970: 0)
    private var request: ExportRequest {
        ExportRequest(
            title: "Quarterly Invoice",
            scannedAt: scannedAt,
            body: "Cost (USD)\nTotal 40",
            summary: "A short invoice.",
            averageConfidence: 0.92,
            source: "Camera"
        )
    }

    @Test func plainTextCarriesTheMetaLine() {
        let text = DocumentExporter.plainText(request)
        #expect(text.hasPrefix("Quarterly Invoice\n"))
        #expect(text.contains("Scanned 1970-01-01T00:00:00Z · Camera · confidence 92%"))
        #expect(text.contains("A short invoice."))
        #expect(text.contains("Cost (USD)"))
        #expect(!text.contains("# "))
    }

    @Test func markdownUsesAHeading() {
        let text = DocumentExporter.markdown(request)
        #expect(text.hasPrefix("# Quarterly Invoice\n"))
        #expect(text.hasSuffix("\n"))
        #expect(text.contains("Total 40"))
    }

    @Test func fileNameIsStable() {
        let name = DocumentExporter.suggestedFileName(
            "Quarterly Invoice",
            format: .markdown,
            scannedAt: scannedAt
        )
        #expect(name == "quarterly-invoice-19700101-000000.md")
        #expect(ExportFormat.pdf.fileExtension == "pdf")
        #expect(ExportFormat.plainText.contentTypeIdentifier == "public.plain-text")
    }

    @Test func pdfIsAReadableDocument() throws {
        let data = DocumentExporter.export(request, as: .pdf)
        let raw = String(decoding: data, as: UTF8.self)
        #expect(raw.hasPrefix("%PDF-1."))
        #expect(raw.contains("%%EOF"))
        #if canImport(PDFKit)
        let pdf = try #require(PDFDocument(data: data))
        #expect(pdf.pageCount >= 1)
        let text = pdf.string ?? ""
        #expect(text.contains("Cost (USD)"))
        #expect(text.contains("Total 40"))
        #else
        #expect(raw.contains("(Cost \\(USD\\))"))
        #expect(raw.contains("(Total 40)"))
        let marker = "startxref\n"
        let markerRange = raw.range(of: marker)
        #expect(markerRange != nil)
        if let markerRange {
            let offsetLine = raw[markerRange.upperBound...].prefix { $0 != "\n" }
            let offset = Int(offsetLine) ?? -1
            let xref = String(decoding: data.dropFirst(offset).prefix(4), as: UTF8.self)
            #expect(xref == "xref")
        }
        #endif
    }

    @Test func pureSwiftPDFHasValidXrefAndContent() {
        let data = PDFWriter.makePureSwift(
            title: "Quarterly Invoice",
            meta: "Meta",
            body: "Cost (USD)\nTotal 40"
        )
        let raw = String(decoding: data, as: UTF8.self)
        #expect(raw.hasPrefix("%PDF-1.4\n"))
        #expect(raw.contains("%%EOF"))
        #expect(raw.contains("(Cost \\(USD\\))"))
        #expect(raw.contains("(Total 40)"))
        let marker = "startxref\n"
        let markerRange = raw.range(of: marker)
        #expect(markerRange != nil)
        if let markerRange {
            let offsetLine = raw[markerRange.upperBound...].prefix { $0 != "\n" }
            let offset = Int(offsetLine) ?? -1
            let xref = String(decoding: data.dropFirst(offset).prefix(4), as: UTF8.self)
            #expect(xref == "xref")
        }
    }

    @Test func pdfKeepsLatin1AndWinAnsiExtendedBytes() {
        let literal = PDFWriter.pdfLiteral("Café")
        #expect(literal.first == 0x28)
        #expect(literal.contains(0xE9))
        #expect(!literal.contains(0x3F))

        let decomposed = PDFWriter.pdfLiteral("Cafe\u{0301}")
        #expect(decomposed.contains(0xE9))
        #expect(!decomposed.contains(0x3F))

        let extended = PDFWriter.pdfLiteral("€100 ™ Œ š")
        #expect(extended.contains(0x80))
        #expect(extended.contains(0x99))
        #expect(extended.contains(0x8C))
        #expect(extended.contains(0x9A))
        #expect(!extended.contains(0x3F))
    }

    @Test func pdfDoesNotMapNonWinAnsiCharactersToQuestionMarks() throws {
        let unicodeBody = "Café €100 — 日本語 · Привет · α+β=γ · łódź · → ✓"
        let unicodeRequest = ExportRequest(
            title: "日本語 Invoice",
            scannedAt: scannedAt,
            body: unicodeBody,
            averageConfidence: 0.95,
            source: "Camera"
        )
        let exported = DocumentExporter.export(unicodeRequest, as: .pdf)
        #if canImport(PDFKit)
        let pdf = try #require(PDFDocument(data: exported))
        let text = pdf.string ?? ""
        #expect(text.contains("日本語"))
        #expect(text.contains("Привет"))
        #expect(text.contains("α+β=γ"))
        #expect(text.contains("łódź"))
        #expect(text.contains("€100"))
        #expect(!text.contains("?"))
        #endif

        let pure = PDFWriter.makePureSwift(
            title: "日本語 Invoice",
            meta: "Meta",
            body: unicodeBody
        )
        let pureRaw = String(decoding: pure, as: UTF8.self)
        let expectedTitleHex = String(decoding: PDFWriter.utf16BEHex("日本語 Invoice"), as: UTF8.self)
        let expectedBodyHex = String(decoding: PDFWriter.utf16BEHex(unicodeBody), as: UTF8.self)
        #expect(pureRaw.contains("/Title \(expectedTitleHex)"))
        #expect(pureRaw.contains("/ActualText \(expectedBodyHex)"))
        #expect(!PDFWriter.pdfLiteral(unicodeBody).contains(0x3F))
        #expect(PDFWriter.pdfLiteral("Is it ready?").contains(0x3F))
    }

    @Test func pdfSplitsLongTextAcrossPagesWithoutTruncatingPast39Pages() throws {
        let lines = (1...2500).map { "Line \($0) of the scanned document stays intact" }
        let long = ExportRequest(
            title: "Notes",
            scannedAt: scannedAt,
            body: lines.joined(separator: "\n"),
            averageConfidence: 0.5,
            source: "Files"
        )
        let exported = DocumentExporter.export(long, as: .pdf)
        #if canImport(PDFKit)
        let pdf = try #require(PDFDocument(data: exported))
        #expect(pdf.pageCount > 40)
        let text = pdf.string ?? ""
        #expect(text.contains("Line 1 of the scanned document stays intact"))
        #expect(text.contains("Line 2500 of the scanned document stays intact"))
        #expect(!text.contains("[truncated]"))
        #endif

        let pure = PDFWriter.makePureSwift(
            title: "Notes",
            meta: "Meta",
            body: lines.joined(separator: "\n")
        )
        let pureRaw = String(decoding: pure, as: UTF8.self)
        let purePages = pureRaw.components(separatedBy: "/Type /Page /Parent").count - 1
        #expect(purePages > 40)
        #expect(pureRaw.contains("(Line 1 of the scanned document stays intact)"))
        #expect(pureRaw.contains("(Line 2500 of the scanned document stays intact)"))
        #expect(!pureRaw.contains("[truncated]"))
    }

    @Test func emptyBodyStillProducesADocument() {
        let empty = ExportRequest(
            title: "wtrgt",
            scannedAt: scannedAt,
            body: "",
            averageConfidence: 0,
            source: "Photos"
        )
        let data = DocumentExporter.export(empty, as: .pdf)
        #expect(String(decoding: data, as: UTF8.self).hasPrefix("%PDF-1."))
        let plain = DocumentExporter.export(empty, as: .plainText)
        #expect(String(decoding: plain, as: UTF8.self).contains("confidence 0%"))
    }
}

@Suite("Diagnostics persistence")
struct DiagnosticsFileStoreTests {
    @Test func savesAndListsPayloadsOnDisk() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("wtrgt-diagnostics-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let metric = Data(#"{"applicationLaunchMetrics":{"totalTime":1.2}}"#.utf8)
        let diagnostic = Data(#"{"crashDiagnostics":[{"exceptionType":"EXC_BAD_ACCESS"}]}"#.utf8)
        let first = try DiagnosticsFileStore.save(
            kind: "metric",
            json: metric,
            at: Date(timeIntervalSince1970: 100),
            root: root
        )
        let second = try DiagnosticsFileStore.save(
            kind: "diagnostic",
            json: diagnostic,
            at: Date(timeIntervalSince1970: 200),
            root: root
        )

        let entries = DiagnosticsFileStore.entries(root: root)
        #expect(entries.count == 2)
        #expect(entries.first?.fileName == second.fileName)
        #expect(entries.last?.fileName == first.fileName)
        #expect(entries.contains { $0.kind == "diagnostic" && $0.byteCount == diagnostic.count })
    }

    @Test func combinedExportContainsEveryPayload() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("wtrgt-diagnostics-export-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        try DiagnosticsFileStore.save(
            kind: "metric",
            json: Data(#"{"metric":true}"#.utf8),
            root: root
        )
        try DiagnosticsFileStore.save(
            kind: "diagnostic",
            json: Data(#"{"hang":true}"#.utf8),
            root: root
        )

        let combined = try DiagnosticsFileStore.combinedJSON(root: root)
        let text = String(decoding: combined, as: UTF8.self)
        #expect(text.contains("\"metric\""))
        #expect(text.contains("\"hang\""))
        let object = try JSONSerialization.jsonObject(with: combined) as? [String: Any]
        let payloads = object?["payloads"] as? [[String: Any]]
        #expect(payloads?.count == 2)

        DiagnosticsFileStore.removeAll(root: root)
        #expect(DiagnosticsFileStore.entries(root: root).isEmpty)
    }
}

@Suite("Script support")
struct ScriptSupportTests {
    @Test func warnsWhenLatinLanguageSeesJapanese() {
        let text = "請求書 合計金額 四千円 お支払い期限 来月末日"
        let warning = ScriptSupport.unsupportedScriptWarning(for: text, languageIdentifiers: ["en-US"])
        #expect(warning != nil)
        #expect(warning?.contains("Japanese") == true)
    }

    @Test func doesNotWarnWhenLanguageMatchesScript() {
        let text = "請求書 合計金額 四千円 お支払い期限 来月末日"
        #expect(ScriptSupport.unsupportedScriptWarning(for: text, languageIdentifiers: ["ja-JP"]) == nil)
    }

    @Test func doesNotWarnForShortOrLatinText() {
        #expect(ScriptSupport.unsupportedScriptWarning(for: "Total 40", languageIdentifiers: ["en-US"]) == nil)
        #expect(ScriptSupport.unsupportedScriptWarning(for: "Привет", languageIdentifiers: ["en-US"]) == nil)
    }

    @Test func warnsForRussianTextReadAsEnglish() {
        let text = "Счёт на оплату № 1042 от двенадцатого декабря"
        let warning = ScriptSupport.unsupportedScriptWarning(for: text, languageIdentifiers: ["en-US"])
        #expect(warning?.contains("Cyrillic") == true)
    }
}

@Suite("Store recovery")
struct StoreRecoveryTests {
    private struct SampleError: LocalizedError {
        var errorDescription: String? { "Corrupt SQLite page" }
    }

    @Test func attemptOpenReturnsFailureInsteadOfSilentFallback() {
        let outcome: StoreOpenOutcome<String> = StoreRecovery.attemptOpen {
            throw SampleError()
        }
        switch outcome {
        case .ready:
            Issue.record("Expected failure outcome instead of silent fallback")
        case .failed(let message):
            #expect(message == "Corrupt SQLite page")
        }
    }

    @Test func attemptOpenReturnsStoreOnSuccess() {
        let outcome = StoreRecovery.attemptOpen { "opened-store" }
        switch outcome {
        case .ready(let store):
            #expect(store == "opened-store")
        case .failed(let message):
            Issue.record("Unexpected failure: \(message)")
        }
    }

    @Test func resetAndReopenRemovesStoreAndSidecarsWithoutTouchingScans() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("wtrgt-store-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let storeURL = root.appendingPathComponent("default.store")
        for url in StoreFileLayout.sidecarURLs(for: storeURL) {
            try Data("corrupt".utf8).write(to: url)
        }
        let scansFolder = root.appendingPathComponent("Scans", isDirectory: true)
        try FileManager.default.createDirectory(at: scansFolder, withIntermediateDirectories: true)
        let videoFile = scansFolder.appendingPathComponent("video.mov")
        try Data("video".utf8).write(to: videoFile)

        let outcome = StoreRecovery.resetAndReopen(storeURL: storeURL) {
            for url in StoreFileLayout.sidecarURLs(for: storeURL) {
                #expect(!FileManager.default.fileExists(atPath: url.path))
            }
            return "reopened-store"
        }

        switch outcome {
        case .ready(let store):
            #expect(store == "reopened-store")
        case .failed(let message):
            Issue.record("Expected reopen to succeed: \(message)")
        }
        #expect(FileManager.default.fileExists(atPath: videoFile.path))
    }
}

@Suite("Background tasks")
struct BackgroundTaskPolicyTests {
    @Test func permittedIdentifiersContainNoWildcards() {
        #expect(BackgroundTaskPolicy.permittedIdentifiers == [
            "com.willcraig.wtrgt.continued",
            "com.willcraig.wtrgt.finish-scan",
        ])
        for identifier in BackgroundTaskPolicy.permittedIdentifiers {
            #expect(BackgroundTaskPolicy.isValidPermittedIdentifier(identifier))
            #expect(!identifier.contains("*"))
        }
        #expect(!BackgroundTaskPolicy.isValidPermittedIdentifier("com.willcraig.wtrgt.continued.*"))
        #expect(!BackgroundTaskPolicy.isValidPermittedIdentifier(""))
        #expect(!BackgroundTaskPolicy.isValidPermittedIdentifier("com.willcraig..wtrgt"))
    }

    @Test func infoPlistMatchesPermittedIdentifiersWithoutWildcards() throws {
        let testFile = URL(fileURLWithPath: #filePath)
        let repoRoot = testFile
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
        let plistURL = repoRoot.appendingPathComponent("Wtrgt/Info.plist")
        let data = try Data(contentsOf: plistURL)
        let plist = try PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        let identifiers = plist?["BGTaskSchedulerPermittedIdentifiers"] as? [String] ?? []
        #expect(identifiers == BackgroundTaskPolicy.permittedIdentifiers)
        #expect(identifiers.allSatisfy { BackgroundTaskPolicy.isValidPermittedIdentifier($0) })
    }

    @Test func activityTrackerEndsWithLastFractionOnCancelAndClearsState() {
        var tracker = ProcessingActivityTracker<String>()
        let id = UUID()
        tracker.start("activity-1", for: id)
        #expect(tracker.activeIDs == [id])

        let active = tracker.recordProgress(0.45, for: id)
        #expect(active == "activity-1")

        let cancelled = tracker.end(for: id, finalFraction: nil)
        #expect(cancelled?.activity == "activity-1")
        #expect(cancelled?.fraction == 0.45)
        #expect(tracker.activeIDs.isEmpty)
        #expect(tracker.end(for: id, finalFraction: nil) == nil)
    }

    @Test func activityTrackerUsesFinalFractionOnCompletionAndClampsProgress() {
        var tracker = ProcessingActivityTracker<String>()
        let id = UUID()
        tracker.start("activity-2", for: id)
        _ = tracker.recordProgress(1.5, for: id)
        let completed = tracker.end(for: id, finalFraction: 1)
        #expect(completed?.activity == "activity-2")
        #expect(completed?.fraction == 1)
    }
}

@Suite("Temporary recording cleanup")
struct TemporaryRecordingCleanupTests {
    @Test func removesManagedTempVideoAndLeavesExternalFilesIntact() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("wtrgt-cleanup-test-\(UUID().uuidString)", isDirectory: true)
        let fakeTemp = root.appendingPathComponent("tmp", isDirectory: true)
        let fakeAppSupport = root.appendingPathComponent("Scans", isDirectory: true)
        try FileManager.default.createDirectory(at: fakeTemp, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: fakeAppSupport, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let tempRecording = fakeTemp.appendingPathComponent("wtrgt-1234.mov")
        let durableCopy = fakeAppSupport.appendingPathComponent("wtrgt-1234.mov")
        let unrelated = fakeTemp.appendingPathComponent("other.mov")
        try Data("a".utf8).write(to: tempRecording)
        try Data("b".utf8).write(to: durableCopy)
        try Data("c".utf8).write(to: unrelated)

        TemporaryRecordingCleanup.removeIfManagedVideo(tempRecording, temporaryDirectory: fakeTemp)
        TemporaryRecordingCleanup.removeIfManagedVideo(durableCopy, temporaryDirectory: fakeTemp)
        TemporaryRecordingCleanup.removeIfManagedVideo(unrelated, temporaryDirectory: fakeTemp)

        #expect(!FileManager.default.fileExists(atPath: tempRecording.path))
        #expect(FileManager.default.fileExists(atPath: durableCopy.path))
        #expect(FileManager.default.fileExists(atPath: unrelated.path))
    }

    @Test func sweepDeletesOrphanedRecordingsWhilePreservingPendingImport() throws {
        let fakeTemp = FileManager.default.temporaryDirectory
            .appendingPathComponent("wtrgt-sweep-test-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: fakeTemp, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: fakeTemp) }

        let orphanedCamera = fakeTemp.appendingPathComponent("wtrgt-camera.mov")
        let orphanedFile = fakeTemp.appendingPathComponent("wtrgt-file-abc.mov")
        let orphanedPhoto = fakeTemp.appendingPathComponent("wtrgt-photo-def.mov")
        let pendingShortcut = fakeTemp.appendingPathComponent("wtrgt-import-pending.mov")
        let unrelated = fakeTemp.appendingPathComponent("notes.txt")
        for url in [orphanedCamera, orphanedFile, orphanedPhoto, pendingShortcut, unrelated] {
            try Data("x".utf8).write(to: url)
        }

        let removed = TemporaryRecordingCleanup.sweepOrphanedRecordings(
            in: fakeTemp,
            preserving: [pendingShortcut]
        )

        #expect(removed == 3)
        #expect(!FileManager.default.fileExists(atPath: orphanedCamera.path))
        #expect(!FileManager.default.fileExists(atPath: orphanedFile.path))
        #expect(!FileManager.default.fileExists(atPath: orphanedPhoto.path))
        #expect(FileManager.default.fileExists(atPath: pendingShortcut.path))
        #expect(FileManager.default.fileExists(atPath: unrelated.path))
    }

    @Test func removesTemporaryExportsOnlyInsideTempDirectory() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("wtrgt-export-cleanup-\(UUID().uuidString)", isDirectory: true)
        let fakeTemp = root.appendingPathComponent("tmp", isDirectory: true)
        let outside = root.appendingPathComponent("Documents", isDirectory: true)
        try FileManager.default.createDirectory(at: fakeTemp, withIntermediateDirectories: true)
        try FileManager.default.createDirectory(at: outside, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }

        let tempPDF = fakeTemp.appendingPathComponent("invoice.pdf")
        let outsidePDF = outside.appendingPathComponent("invoice.pdf")
        try Data("pdf".utf8).write(to: tempPDF)
        try Data("pdf".utf8).write(to: outsidePDF)

        TemporaryRecordingCleanup.removeTemporaryExport(tempPDF, temporaryDirectory: fakeTemp)
        TemporaryRecordingCleanup.removeTemporaryExport(outsidePDF, temporaryDirectory: fakeTemp)

        #expect(!FileManager.default.fileExists(atPath: tempPDF.path))
        #expect(FileManager.default.fileExists(atPath: outsidePDF.path))
    }

    @Test func resolvesSymlinkedTempDirectoryPaths() throws {
        let root = FileManager.default.temporaryDirectory
            .appendingPathComponent("wtrgt-symlink-cleanup-\(UUID().uuidString)", isDirectory: true)
        let realTemp = root.appendingPathComponent("private-tmp", isDirectory: true)
        let symlinkTemp = root.appendingPathComponent("var-tmp", isDirectory: true)
        try FileManager.default.createDirectory(at: realTemp, withIntermediateDirectories: true)
        try FileManager.default.createSymbolicLink(at: symlinkTemp, withDestinationURL: realTemp)
        defer { try? FileManager.default.removeItem(at: root) }

        let viaReal = realTemp.appendingPathComponent("wtrgt-symlink.mov")
        try Data("video".utf8).write(to: viaReal)

        TemporaryRecordingCleanup.removeIfManagedVideo(viaReal, temporaryDirectory: symlinkTemp)
        #expect(!FileManager.default.fileExists(atPath: viaReal.path))
    }
}
