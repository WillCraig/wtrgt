import Foundation

/// Detects when recognized text uses a script that the configured recognition
/// languages do not cover, so the detail screen can warn instead of presenting
/// confident nonsense as a finished scan.
public enum ScriptSupport {
    public enum Script: String, CaseIterable, Sendable {
        case latin
        case cyrillic
        case greek
        case arabic
        case hebrew
        case devanagari
        case thai
        case han
        case kana
        case hangul

        public var displayName: String {
            switch self {
            case .latin: return "Latin"
            case .cyrillic: return "Cyrillic"
            case .greek: return "Greek"
            case .arabic: return "Arabic"
            case .hebrew: return "Hebrew"
            case .devanagari: return "Devanagari"
            case .thai: return "Thai"
            case .han: return "Chinese"
            case .kana: return "Japanese"
            case .hangul: return "Korean"
            }
        }
    }

    /// Scripts a language identifier can read.
    public static func scripts(for languageIdentifier: String) -> Set<Script> {
        let lower = languageIdentifier.lowercased()
        let code = lower.split(whereSeparator: { $0 == "-" || $0 == "_" }).first.map(String.init) ?? lower
        switch code {
        case "zh", "cmn", "yue":
            return [.han, .latin]
        case "ja":
            return [.han, .kana, .latin]
        case "ko":
            return [.hangul, .latin]
        case "ru", "uk", "bg", "sr", "mk", "be", "kk", "ky", "tg", "mn":
            return [.cyrillic, .latin]
        case "el":
            return [.greek, .latin]
        case "ar", "fa", "ur", "ps", "sd", "ug":
            return [.arabic, .latin]
        case "he", "iw", "yi":
            return [.hebrew, .latin]
        case "hi", "mr", "ne", "sa", "kok", "mai":
            return [.devanagari, .latin]
        case "th":
            return [.thai, .latin]
        default:
            return [.latin]
        }
    }

    public static func detectedCounts(_ text: String) -> [Script: Int] {
        var counts: [Script: Int] = [:]
        for scalar in text.unicodeScalars where CharacterSet.letters.contains(scalar) {
            let script = script(for: scalar)
            counts[script, default: 0] += 1
        }
        return counts
    }

    /// Returns a warning when a significant share of the letters in `text`
    /// belong to a script none of `languageIdentifiers` can read.
    public static func unsupportedScriptWarning(
        for text: String,
        languageIdentifiers: [String]
    ) -> String? {
        let counts = detectedCounts(text)
        let total = counts.values.reduce(0, +)
        guard total >= 12 else { return nil }
        let allowed = languageIdentifiers.reduce(into: Set<Script>()) { result, identifier in
            result.formUnion(scripts(for: identifier))
        }
        let unsupported = counts
            .filter { !allowed.contains($0.key) && $0.value > 0 }
            .sorted { $0.value > $1.value }
        guard let top = unsupported.first,
              Double(top.value) / Double(total) >= 0.2 else { return nil }
        let hasHan = unsupported.contains { $0.key == .han }
        let hasKana = unsupported.contains { $0.key == .kana }
        let name = (hasHan && hasKana) ? "Japanese" : top.key.displayName
        return "This page looks like it uses \(name) script, which the selected recognition language cannot read. Choose its language in Settings, then re-read the video."
    }

    private static func script(for scalar: UnicodeScalar) -> Script {
        let value = scalar.value
        switch value {
        case 0x0400...0x052F, 0x2DE0...0x2DFF, 0xA640...0xA69F:
            return .cyrillic
        case 0x0370...0x03FF, 0x1F00...0x1FFF:
            return .greek
        case 0x0600...0x06FF, 0x0750...0x077F, 0x08A0...0x08FF, 0xFB50...0xFDFF, 0xFE70...0xFEFF:
            return .arabic
        case 0x0590...0x05FF:
            return .hebrew
        case 0x0900...0x097F, 0xA8E0...0xA8FF:
            return .devanagari
        case 0x0E00...0x0E7F:
            return .thai
        case 0x3040...0x30FF, 0x31F0...0x31FF, 0xFF66...0xFF9F:
            return .kana
        case 0xAC00...0xD7AF, 0x1100...0x11FF, 0x3130...0x318F:
            return .hangul
        case 0x4E00...0x9FFF, 0x3400...0x4DBF, 0xF900...0xFAFF, 0x20000...0x2FA1F:
            return .han
        default:
            return .latin
        }
    }
}
