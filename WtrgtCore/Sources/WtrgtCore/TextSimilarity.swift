import Foundation

public enum TextSimilarity {
    /// Case-folded, diacritic-folded text with punctuation treated as spacing.
    public static func normalize(_ text: String) -> String {
        let folded = text.folding(
            options: [.caseInsensitive, .diacriticInsensitive],
            locale: Locale(identifier: "en_US_POSIX")
        )
        var characters: [Character] = []
        var pendingSpace = false
        for character in folded {
            if character.isLetter || character.isNumber {
                if pendingSpace, !characters.isEmpty {
                    characters.append(" ")
                }
                pendingSpace = false
                characters.append(character)
            } else {
                pendingSpace = true
            }
        }
        return String(characters)
    }

    public static func digitTokens(_ text: String) -> [String] {
        let normalized = normalize(text)
        var tokens: [String] = []
        var current = ""
        for character in normalized {
            if character.isNumber {
                current.append(character)
            } else if !current.isEmpty {
                tokens.append(current)
                current = ""
            }
        }
        if !current.isEmpty {
            tokens.append(current)
        }
        return tokens
    }

    public static func ratio(_ lhs: String, _ rhs: String) -> Double {
        let left = normalize(lhs)
        let right = normalize(rhs)
        if left.isEmpty && right.isEmpty { return 1 }
        if left.isEmpty || right.isEmpty { return 0 }
        if left == right { return 1 }
        if left.count > 800 || right.count > 800 {
            return tokenJaccard(left, right)
        }
        let distance = levenshtein(Array(left), Array(right))
        return 1 - (Double(distance) / Double(max(left.count, right.count)))
    }

    /// True when two OCR strings are the same words. Differing digit runs,
    /// such as invoice numbers, stay distinct so a one-character numeric
    /// change is not treated as noise.
    public static func canBeSameReading(_ lhs: String, _ rhs: String, threshold: Double) -> Bool {
        let left = normalize(lhs)
        let right = normalize(rhs)
        if left == right { return true }
        if digitTokens(left) != digitTokens(right) { return false }
        return ratio(left, right) >= threshold
    }

    static func levenshtein(_ left: [Character], _ right: [Character]) -> Int {
        if left.isEmpty { return right.count }
        if right.isEmpty { return left.count }
        var previous = Array(0...right.count)
        var current = Array(repeating: 0, count: right.count + 1)
        for leftIndex in 1...left.count {
            current[0] = leftIndex
            for rightIndex in 1...right.count {
                let substitution = left[leftIndex - 1] == right[rightIndex - 1] ? 0 : 1
                current[rightIndex] = min(
                    current[rightIndex - 1] + 1,
                    previous[rightIndex] + 1,
                    previous[rightIndex - 1] + substitution
                )
            }
            swap(&previous, &current)
        }
        return previous[right.count]
    }

    /// True when two normalized cells are the same words, tolerating small
    /// spacing, punctuation, or glyph differences.
    public static func cellsMatch(_ lhs: String, _ rhs: String) -> Bool {
        let left = normalize(lhs)
        let right = normalize(rhs)
        if left == right { return true }
        if left.isEmpty || right.isEmpty { return false }
        if left.contains(right) || right.contains(left) { return true }
        let leftTokens = Set(left.split(separator: " ").map(String.init))
        let rightTokens = Set(right.split(separator: " ").map(String.init))
        let union = leftTokens.union(rightTokens)
        if !union.isEmpty {
            let jaccard = Double(leftTokens.intersection(rightTokens).count) / Double(union.count)
            if jaccard >= 0.8 { return true }
        }
        return ratio(left, right) >= 0.8
    }

    private static func tokenJaccard(_ lhs: String, _ rhs: String) -> Double {
        let left = Set(lhs.split(separator: " ").map(String.init))
        let right = Set(rhs.split(separator: " ").map(String.init))
        if left.isEmpty && right.isEmpty { return 1 }
        let union = left.union(right)
        guard !union.isEmpty else { return 0 }
        return Double(left.intersection(right).count) / Double(union.count)
    }
}
