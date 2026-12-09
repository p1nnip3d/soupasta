import Foundation

enum RecipeLanguage {
    private static let words = try! NSRegularExpression(pattern: #"\p{L}+"#)
    private static let known: Set<String> = [
        "m", "l", "s", "xl", "g", "kg", "ml", "c", "f", "bbq", "wok", "ph", "tofu", "nutella", "oreo", "philadelphia"
    ]
    private static let phrases = #"(?i)\b(?:al dente|sous[ -]vide|air[ -]fryer|poke bowl)\b"#

    private static func tokens(_ value: String) -> [String] {
        let normalized = value.precomposedStringWithCanonicalMapping.lowercased()
        return words.matches(in: normalized, range: NSRange(normalized.startIndex..., in: normalized))
            .compactMap { Range($0.range, in: normalized).map { String(normalized[$0]) } }
    }

    private static func latin(_ word: String) -> Bool {
        word.range(of: #"^\p{Latin}+$"#, options: .regularExpression) != nil
    }

    static func terms(_ values: [String]) -> Set<String> {
        Set(values.flatMap(tokens).filter(latin))
    }

    static func broken(_ value: String, allowing allowed: Set<String>) -> Bool {
        let text = value.replacingOccurrences(of: phrases, with: "", options: .regularExpression)
        return tokens(text).contains { word in
            if word.range(of: #"^\p{Cyrillic}+$"#, options: .regularExpression) != nil { return false }
            return !latin(word) || !(allowed.contains(word) || known.contains(word))
        }
    }
}

extension Recipe {
    var hasBrokenInstructions: Bool {
        let allowed = RecipeLanguage.terms([title] + ingredients.map(\.name))
        return ((prepSteps ?? []) + steps).contains { RecipeLanguage.broken($0, allowing: allowed) }
    }

    func hasBrokenText(allowing terms: Set<String>) -> Bool {
        let baseFields = [title, description] + ingredients.flatMap { [$0.name, $0.unit] }
        return (baseFields + (prepSteps ?? []) + steps).contains { RecipeLanguage.broken($0, allowing: terms) }
    }
}
