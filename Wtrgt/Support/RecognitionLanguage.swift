import Foundation
import Vision

/// Chooses the Vision recognition languages from the user's setting and the
/// device's preferred languages, intersected with what Vision supports.
enum RecognitionLanguagePolicy {
    static let settingKey = "wtrgt.recognitionLanguage"
    static let automaticValue = "auto"

    static var supportedLanguages: [Locale.Language] {
        RecognizeTextRequest().supportedRecognitionLanguages
    }

    static var selectedValue: String {
        UserDefaults.standard.string(forKey: settingKey) ?? automaticValue
    }

    static var isAutomatic: Bool {
        selectedValue == automaticValue
    }

    static var selectedLanguage: Locale.Language? {
        guard !isAutomatic else { return nil }
        return supportedLanguages.first { $0.maximalIdentifier == selectedValue }
    }

    static var configuredLanguages: [Locale.Language] {
        let supported = supportedLanguages
        if let selected = selectedLanguage {
            return [selected]
        }
        var matched: [Locale.Language] = []
        for identifier in Locale.preferredLanguages {
            let preferred = Locale.Language(identifier: identifier)
            guard let language = bestMatch(for: preferred, in: supported),
                  !matched.contains(where: { $0.maximalIdentifier == language.maximalIdentifier })
            else { continue }
            matched.append(language)
        }
        if matched.isEmpty, let fallback = supported.first {
            matched = [fallback]
        }
        return matched
    }

    static var configuredIdentifiers: [String] {
        configuredLanguages.map(\.maximalIdentifier)
    }

    static func displayName(for language: Locale.Language) -> String {
        let name = Locale.current.localizedString(forIdentifier: language.maximalIdentifier)
            ?? Locale.current.localizedString(forLanguageCode: language.languageCode?.identifier ?? "")
            ?? language.minimalIdentifier
        let region = language.region?.identifier
        if let region, let localizedRegion = Locale.current.localizedString(forRegionCode: region) {
            return "\(name) (\(localizedRegion))"
        }
        return name
    }

    static var summary: String {
        if isAutomatic {
            let names = configuredLanguages.map(displayName(for:))
            return names.isEmpty ? "Automatic" : "Automatic — \(names.joined(separator: ", "))"
        }
        if let selected = selectedLanguage {
            return displayName(for: selected)
        }
        return "Automatic"
    }

    private static func bestMatch(
        for preferred: Locale.Language,
        in supported: [Locale.Language]
    ) -> Locale.Language? {
        if let exact = supported.first(where: {
            $0.maximalIdentifier == preferred.maximalIdentifier
        }) {
            return exact
        }
        let preferredCode = preferred.languageCode?.identifier
        let preferredScript = preferred.script?.identifier
        if let sameLanguage = supported.first(where: {
            $0.languageCode?.identifier == preferredCode
                && (preferredScript == nil || $0.script?.identifier == preferredScript)
        }) {
            return sameLanguage
        }
        return supported.first(where: { $0.languageCode?.identifier == preferredCode })
    }
}
