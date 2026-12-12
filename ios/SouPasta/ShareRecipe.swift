import Foundation

/// Builds the same share links as the site (recipe-share.mjs): the recipe travels inside the link
/// as JSON with short field names, compressed with raw DEFLATE and encoded as base64url.
enum RecipeShare {
    static let site = URL(string: "https://soupasta.onrender.com/")!

    static func url(for recipe: Recipe) -> URL? {
        var payload: [String: Any] = [
            "v": 1,
            "t": recipe.title,
            "d": recipe.description,
            "c": recipe.categoryName,
            "m": recipe.time,
            "f": recipe.difficulty,
            "s": recipe.servings,
            "i": recipe.ingredients.map { [$0.name, $0.amount, $0.unit] as [Any] },
            "st": recipe.steps,
            "g": [recipe.vegetarian == true, recipe.dairyFree == true, recipe.glutenFree == true],
        ]
        if let prep = recipe.prepSteps, !prep.isEmpty { payload["p"] = prep }
        if let tips = recipe.tips, !tips.isEmpty { payload["tp"] = tips }
        guard let json = try? JSONSerialization.data(withJSONObject: payload),
              let packed = try? (json as NSData).compressed(using: .zlib) as Data else { return nil }
        let encoded = packed.base64EncodedString()
            .replacingOccurrences(of: "+", with: "-")
            .replacingOccurrences(of: "/", with: "_")
            .replacingOccurrences(of: "=", with: "")
        return URL(string: site.absoluteString + "#share=" + encoded)
    }
}
