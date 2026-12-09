import Foundation
import JavaScriptCore

/// Bundle the same matching rules as the web app. Only catalogue data is passed into the script.
final class CatalogMatcher {
    private let context: JSContext

    init?() {
        guard let context = JSContext() else { return nil }
        for name in ["kitchen-preferences", "catalog-matching"] {
            guard let url = Bundle.main.url(forResource: name, withExtension: "mjs"),
                  let source = try? String(contentsOf: url, encoding: .utf8) else { return nil }

            // Both bundled modules are self-contained once loaded in dependency order.
            let script = source
                .replacingOccurrences(of: #"(?m)^(?:import |export \{).*;\s*$"#, with: "", options: .regularExpression)
                .replacingOccurrences(of: #"(?m)^export (?=function )"#, with: "", options: .regularExpression)
            context.evaluateScript(script, withSourceURL: url)
            guard context.exception == nil else { return nil }
        }
        guard context.objectForKeyedSubscript("prepareStoreLookup")?.isObject == true else { return nil }
        self.context = context
    }

    func lookup(_ item: Ingredient, title: String, scale: Double, allergies: [String]) -> Lookup? {
        let input: [String: Any] = ["name": item.name, "unit": item.unit, "amount": item.amount]
        guard let rule = context.objectForKeyedSubscript("prepareStoreLookup")
                .call(withArguments: [input, title, scale, allergies]),
              let queries = rule.objectForKeyedSubscript("queries")?.toArray() as? [String] else { return nil }
        return Lookup(rule: rule, queries: queries)
    }

    struct Lookup {
        let rule: JSValue
        let queries: [String]

        var hint: String? { rule.objectForKeyedSubscript("hint")?.toString() }

        func rank(_ candidates: [[String: Any]]) -> [[String: Any]] {
            rule.invokeMethod("rank", withArguments: [candidates])?.toArray() as? [[String: Any]] ?? []
        }

        var pageLimit: Int { Int(rule.objectForKeyedSubscript("pageLimit")?.toInt32() ?? 3) }

        func substitutes(_ candidates: [[String: Any]]) -> [[String: Any]] {
            rule.invokeMethod("substitutes", withArguments: [candidates])?.toArray() as? [[String: Any]] ?? []
        }

        func productHint(_ item: Ingredient, matches: [[String: Any]]) -> String? {
            rule.context.objectForKeyedSubscript("storeProductHint")?
                .call(withArguments: [["name": item.name], matches])?.toString()
        }
    }
}
