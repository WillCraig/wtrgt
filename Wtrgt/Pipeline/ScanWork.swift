import AVFoundation
import Foundation
import WtrgtCore

struct ScanDraft: Sendable {
    var title: String
    var plainText: String
    var summary: String?
    var averageConfidence: Double
    var duration: Double
    var thumbnailJPEG: Data?
    var cleanedWithModel: Bool
    var recognitionLanguage: String
    var recognitionWarning: String?
}

enum ScanWork {
    static func process(
        url: URL,
        cleanup: Bool,
        summarize: Bool,
        recognitionLanguages: [Locale.Language] = RecognitionLanguagePolicy.configuredLanguages,
        automaticallyDetectsLanguage: Bool = RecognitionLanguagePolicy.isAutomatic,
        checkpoint: ScanCheckpoint?,
        checkpointURL: URL?,
        onProgress: @escaping @Sendable (Double, String) -> Void
    ) async throws -> ScanDraft {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        let safeDuration = duration.isFinite ? duration : 0
        let interval = SampleCadence.interval(duration: safeDuration)
        let start = checkpoint?.nextTime ?? 0
        let expected = max(1, Int((max(0, safeDuration - start) / interval).rounded(.up)))

        var fragments = checkpoint?.fragments ?? []
        var tables = checkpoint?.tables ?? []
        var thumbnail: Data?
        var seen = 0
        let stream = VideoFrameSampler.samples(
            url: url,
            startingAt: start,
            startingFrameIndex: checkpoint?.nextFrameIndex ?? 0
        )
        for try await sample in stream {
            if Task.isCancelled { throw CancellationError() }
            let includeTables = sample.frameIndex.isMultiple(of: 4)
            let read = await VisionTextRecognizer.read(
                image: sample.image,
                frameIndex: sample.frameIndex,
                timestamp: sample.time,
                level: .accurate,
                includeTables: includeTables,
                recognitionLanguages: recognitionLanguages,
                automaticallyDetectsLanguage: automaticallyDetectsLanguage
            )
            if thumbnail == nil {
                thumbnail = ScanFiles.jpegData(from: sample.image)
            }
            fragments.append(contentsOf: read.fragments)
            if includeTables, !read.tables.isEmpty {
                tables = TableMarkdown.deduplicated(tables + read.tables)
            }
            seen += 1
            let fraction = min(0.92, Double(seen) / Double(expected))
            onProgress(fraction, "Frame \(seen)")
            if seen.isMultiple(of: 12), let checkpointURL {
                let saved = ScanCheckpoint(
                    nextTime: sample.time + 0.01,
                    nextFrameIndex: sample.frameIndex + 1,
                    fragments: fragments,
                    tables: tables
                )
                if let data = try? JSONEncoder().encode(saved) {
                    try? data.write(to: checkpointURL, options: .atomic)
                }
            }
        }

        onProgress(0.94, "Ordering the text")
        let transcript = TextMerger().merge(fragments)
        let withTables = TranscriptAssembly.appendingNovelTables(body: transcript.plainText, tables: tables)
        onProgress(0.97, "Checking the on-device model")
        let refined = await OnDeviceRefiner.refine(
            text: withTables,
            cleanup: cleanup,
            summarize: summarize
        )
        let languageIdentifiers = recognitionLanguages.map(\.maximalIdentifier)
        let warning = automaticallyDetectsLanguage
            ? nil
            : ScriptSupport.unsupportedScriptWarning(
                for: refined.text,
                languageIdentifiers: languageIdentifiers
            )
        let languageLabel: String
        if automaticallyDetectsLanguage {
            languageLabel = "Automatic"
        } else if let first = languageIdentifiers.first {
            languageLabel = first
        } else {
            languageLabel = "Automatic"
        }
        let title = refined.title ?? fallbackTitle(from: refined.text)
        onProgress(1, "Done")
        return ScanDraft(
            title: title,
            plainText: refined.text,
            summary: refined.summary,
            averageConfidence: transcript.averageConfidence,
            duration: safeDuration,
            thumbnailJPEG: thumbnail,
            cleanedWithModel: refined.usedModel,
            recognitionLanguage: languageLabel,
            recognitionWarning: warning
        )
    }

    static func fallbackTitle(from text: String) -> String {
        let line = text
            .split(whereSeparator: \.isNewline)
            .first
            .map(String.init)?
            .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if line.isEmpty {
            return "Scan \(Date.now.formatted(date: .abbreviated, time: .omitted))"
        }
        if line.count <= 60 { return line }
        return String(line.prefix(60)).trimmingCharacters(in: .whitespaces) + "…"
    }
}
