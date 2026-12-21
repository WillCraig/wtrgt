import CoreGraphics
import Foundation
import Vision
import WtrgtCore

struct FrameRead: Sendable {
    var fragments: [TextFragment]
    var tables: [TableGrid]
}

/// On-device Vision. Live frames use fast text recognition. The saved-video
/// pass uses accurate recognition and, on some frames, document structure.
/// Not compiled in the authoring environment.
enum VisionTextRecognizer {
    enum Level: Sendable {
        case fast
        case accurate
    }

    static func read(
        image: CGImage,
        frameIndex: Int,
        timestamp: Double,
        level: Level,
        includeTables: Bool,
        recognitionLanguages: [Locale.Language] = RecognitionLanguagePolicy.configuredLanguages,
        automaticallyDetectsLanguage: Bool = RecognitionLanguagePolicy.isAutomatic
    ) async -> FrameRead {
        let geometric = (try? await recognizeText(
            image: image,
            frameIndex: frameIndex,
            timestamp: timestamp,
            level: level,
            recognitionLanguages: recognitionLanguages,
            automaticallyDetectsLanguage: automaticallyDetectsLanguage
        )) ?? []
        if !geometric.isEmpty && !includeTables {
            return FrameRead(fragments: geometric, tables: [])
        }
        let document = try? await recognizeDocument(image: image)
        let tables = includeTables ? (document?.tables ?? []) : []
        if !geometric.isEmpty {
            return FrameRead(fragments: geometric, tables: tables)
        }
        let lines = syntheticLines(
            document?.transcript ?? "",
            frameIndex: frameIndex,
            timestamp: timestamp
        )
        return FrameRead(fragments: lines, tables: tables)
    }

    private static func recognizeText(
        image: CGImage,
        frameIndex: Int,
        timestamp: Double,
        level: Level,
        recognitionLanguages: [Locale.Language],
        automaticallyDetectsLanguage: Bool
    ) async throws -> [TextFragment] {
        var request = RecognizeTextRequest()
        request.recognitionLevel = level == .fast ? .fast : .accurate
        request.usesLanguageCorrection = level == .accurate
        if !recognitionLanguages.isEmpty {
            request.recognitionLanguages = recognitionLanguages
        }
        // Automatic detection is only worth it on the accurate pass, which
        // can afford the extra work; the fast live pass uses the chosen list.
        request.automaticallyDetectsLanguage = automaticallyDetectsLanguage && level == .accurate
        let observations = try await request.perform(on: image)
        let size = CGSize(width: CGFloat(image.width), height: CGFloat(image.height))
        guard size.width > 0, size.height > 0 else { return [] }
        var fragments: [TextFragment] = []
        for observation in observations {
            guard let candidate = observation.topCandidates(1).first else { continue }
            let text = candidate.string.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { continue }
            let converted = observation.boundingBox.toImageCoordinates(size, origin: .upperLeft)
            fragments.append(
                TextFragment(
                    text: text,
                    confidence: Double(candidate.confidence),
                    bounds: NormalizedRect(
                        x: converted.origin.x / size.width,
                        y: converted.origin.y / size.height,
                        width: converted.width / size.width,
                        height: converted.height / size.height
                    ),
                    frameIndex: frameIndex,
                    timestamp: timestamp
                )
            )
        }
        return fragments
    }

    private struct DocumentRead {
        var transcript: String
        var tables: [TableGrid]
    }

    private static func recognizeDocument(image: CGImage) async throws -> DocumentRead {
        let request = RecognizeDocumentsRequest()
        let observations = try await request.perform(on: image)
        guard let document = observations.first?.document else {
            return DocumentRead(transcript: "", tables: [])
        }
        var tables: [TableGrid] = []
        for table in document.tables {
            var rows: [[String]] = []
            for row in table.rows {
                var cells: [String] = []
                for cell in row {
                    cells.append(cell.content.text.transcript)
                }
                if cells.contains(where: { !TextSimilarity.normalize($0).isEmpty }) {
                    rows.append(cells)
                }
            }
            if !rows.isEmpty {
                tables.append(TableGrid(rows: rows))
            }
        }
        return DocumentRead(transcript: document.text.transcript, tables: tables)
    }

    private static func syntheticLines(
        _ transcript: String,
        frameIndex: Int,
        timestamp: Double
    ) -> [TextFragment] {
        let lines = transcript
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
            .filter { !TextSimilarity.normalize($0).isEmpty }
        return lines.enumerated().map { index, line in
            TextFragment(
                text: line,
                confidence: 0.55,
                bounds: NormalizedRect(
                    x: 0.08,
                    y: min(0.94, 0.05 + Double(index) * 0.04),
                    width: 0.84,
                    height: 0.035
                ),
                frameIndex: frameIndex,
                timestamp: timestamp
            )
        }
    }
}
