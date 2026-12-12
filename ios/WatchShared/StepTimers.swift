import Foundation

/// Durations mentioned in a step ("Вари 8–10 минут" → one 8-minute timer, so you check early).
/// The same rules as cooking-mode.mjs on the site.
enum StepTimers {
    struct Found: Hashable {
        let seconds: Int
        var label: String { StepTimers.label(seconds) }
    }

    private static let pattern = try! NSRegularExpression(
        pattern: #"(\d+(?:[.,]\d+)?)(?:\s*(?:-|–|—|до)\s*(\d+(?:[.,]\d+)?))?\s*(час(?:а|ов)?|ч|мин(?:ут[уы]?|ута)?|сек(?:унд[уы]?|унда)?)(?![а-яё])"#,
        options: [.caseInsensitive])

    static func find(in text: String) -> [Found] {
        var found: [Found] = []
        let range = NSRange(text.startIndex..., in: text)
        for match in pattern.matches(in: text, range: range) {
            guard let numberRange = Range(match.range(at: 1), in: text),
                  let unitRange = Range(match.range(at: 3), in: text),
                  let value = Double(text[numberRange].replacingOccurrences(of: ",", with: ".")) else { continue }
            let unit = text[unitRange].lowercased()
            let multiplier = unit.hasPrefix("ч") ? 3600 : unit.hasPrefix("мин") ? 60 : 1
            let seconds = Int((value * Double(multiplier)).rounded())
            guard (30...12 * 3600).contains(seconds), !found.contains(where: { $0.seconds == seconds }) else { continue }
            found.append(Found(seconds: seconds))
        }
        return Array(found.prefix(3))
    }

    static func label(_ seconds: Int) -> String {
        if seconds % 3600 == 0 { return "\(seconds / 3600) ч" }
        if seconds >= 3600 { return "\(seconds / 3600) ч \(seconds % 3600 / 60) мин" }
        if seconds % 60 == 0 { return "\(seconds / 60) мин" }
        if seconds > 60 { return "\(seconds / 60) мин \(seconds % 60) с" }
        return "\(seconds) с"
    }
}
