import Foundation

public enum ExportFormat: String, Codable, CaseIterable, Sendable {
    case plainText
    case markdown
    case pdf

    public var fileExtension: String {
        switch self {
        case .plainText:
            return "txt"
        case .markdown:
            return "md"
        case .pdf:
            return "pdf"
        }
    }

    public var contentTypeIdentifier: String {
        switch self {
        case .plainText:
            return "public.plain-text"
        case .markdown:
            return "net.daringfireball.markdown"
        case .pdf:
            return "com.adobe.pdf"
        }
    }
}

public struct ExportRequest: Equatable, Sendable {
    public var title: String
    public var scannedAt: Date
    public var body: String
    public var summary: String?
    public var averageConfidence: Double
    public var source: String

    public init(
        title: String,
        scannedAt: Date,
        body: String,
        summary: String? = nil,
        averageConfidence: Double,
        source: String
    ) {
        self.title = title
        self.scannedAt = scannedAt
        self.body = body
        self.summary = summary
        self.averageConfidence = averageConfidence
        self.source = source
    }
}

public enum DocumentExporter {
    public static func export(_ request: ExportRequest, as format: ExportFormat) -> Data {
        switch format {
        case .plainText:
            return Data(plainText(request).utf8)
        case .markdown:
            return Data(markdown(request).utf8)
        case .pdf:
            return PDFWriter.make(title: request.title, meta: meta(request), body: markdownBody(request))
        }
    }

    public static func suggestedFileName(_ title: String, format: ExportFormat, scannedAt: Date) -> String {
        let stamp = fileStamp(scannedAt)
        let slug = slug(title)
        return "\(slug)-\(stamp).\(format.fileExtension)"
    }

    static func plainText(_ request: ExportRequest) -> String {
        var parts = [request.title, meta(request), ""]
        if let summary = cleanedSummary(request.summary) {
            parts.append(summary)
            parts.append("")
        }
        parts.append(request.body)
        return parts.joined(separator: "\n")
    }

    static func markdown(_ request: ExportRequest) -> String {
        var parts = ["# \(request.title)", "", meta(request)]
        if let summary = cleanedSummary(request.summary) {
            parts.append("")
            parts.append(summary)
        }
        parts.append("")
        parts.append(request.body)
        parts.append("")
        return parts.joined(separator: "\n")
    }

    private static func markdownBody(_ request: ExportRequest) -> String {
        var parts: [String] = []
        if let summary = cleanedSummary(request.summary) {
            parts.append(summary)
            parts.append("")
        }
        parts.append(request.body)
        return parts.joined(separator: "\n")
    }

    static func meta(_ request: ExportRequest) -> String {
        let percent = Int((min(1, max(0, request.averageConfidence)) * 100).rounded())
        return "Scanned \(iso8601(request.scannedAt)) · \(request.source) · confidence \(percent)%"
    }

    private static func cleanedSummary(_ summary: String?) -> String? {
        guard let summary else { return nil }
        let trimmed = summary.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func iso8601(_ date: Date) -> String {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter.string(from: date)
    }

    private static func fileStamp(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: date)
    }

    private static func slug(_ title: String) -> String {
        let folded = TextSimilarity.normalize(title)
        let dashed = folded.replacingOccurrences(of: " ", with: "-")
        let trimmed = dashed.trimmingCharacters(in: CharacterSet(charactersIn: "-"))
        if trimmed.isEmpty { return "wtrgt" }
        return String(trimmed.prefix(48))
    }
}
