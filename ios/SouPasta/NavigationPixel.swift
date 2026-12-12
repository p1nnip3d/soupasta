import SwiftUI

struct NavigationPixel: View {
    enum Symbol {
        case home, recipes, week, cart, saved, account, history

        var pixels: [String] {
            switch self {
            case .home:
                Self.mirror(["......i",".....ia","....iaa","...iaaa","..iaaaa",".iiiiii","...ifff","...ifff","...ifii","...ifia","...ifia","...iiii"])
            case .recipes:
                Self.mirror([".iiii..","iffffii","ifffffi","ifaaafi","ifffffi","ifaaffi","ifffffi","ifaaafi","ifffffi","iffffii",".iiii.."])
            case .week:
                ["...ii......ii...","...ia......ai...","..iiiiiiiiiiii..",".ihffffffffffhi.",
                 ".ihffffffffffhi.",".iiiiiiiiiiiiii.",".ifhffihffihffi.",".ifhffihffihffi.",
                 ".iffffiffffiffi.",".iiiiiiiiiiiiii.",".ifaafifaafiffi.",".ifaafifaafiffi.",
                 ".iffffiffffiffi.",".iffffffffffffi.","..iiiiiiiiiiii.."]
            case .cart:
                ["..ii............","...ii...........","....i...........","....i.iiiiiiii..",
                 "....i.ifffffi...","....i.iffffffi..",".....iffffffi...","......ifffffi...",
                 "......iiiiii....","......ii..ii....",".....ii....ii..."]
            case .saved:
                Self.mirror(["...iii..","..ifffi.",".ifhhffi",".ifhffff",".iffffff",".iffffff","..ifffff","...iffff","....ifff",".....iff","......if",".......i"])
            case .account:
                Self.mirror(["......ii",".....iff","....ifff","....ifff",".....iff","......ii",
                             "........",".....iii","....iaaa","...iaaaa","..iaaaaa","..ifffff","..iiiiii"])
            case .history:
                ["....iiii....","..iiffffii..",".iffffffffi.",".ifffkffffi.","iffffkfffffi","iffffkfffffi",
                 "ifkkkkfffffi","iffffffffffi",".iffffffffi.",".iffffffffi.","..iiffffii..","....iiii...."]
            }
        }

        private static func mirror(_ rows: [String]) -> [String] {
            rows.map { $0 + String($0.reversed()) }
        }
    }

    @Environment(\.displayScale) private var displayScale
    let symbol: Symbol
    var selected = false
    var size: CGFloat = 24

    var body: some View {
        Canvas { context, canvas in
            let rows = symbol.pixels
            let width = rows.map(\.count).max() ?? 1
            let available = min(canvas.width / CGFloat(width), canvas.height / CGFloat(rows.count))
            let pixel = max(1, floor(available * displayScale) / displayScale)
            let left = floor((canvas.width - pixel * CGFloat(width)) * displayScale / 2) / displayScale
            let top = floor((canvas.height - pixel * CGFloat(rows.count)) * displayScale / 2) / displayScale
            for (y, row) in rows.enumerated() {
                for (x, element) in row.enumerated() where element != "." {
                    let rect = CGRect(x: left + CGFloat(x) * pixel, y: top + CGFloat(y) * pixel, width: pixel, height: pixel)
                    context.fill(Path(rect), with: .color(color(element)))
                }
            }
        }
        .frame(width: size, height: size)
        .accessibilityHidden(true)
    }

    private func color(_ pixel: Character) -> Color {
        if selected && symbol == .saved {
            switch pixel {
            case "i": return RecipeStyle.redIconOutline
            case "h": return RecipeStyle.redIconHighlight
            default: return RecipeStyle.redIconFill
            }
        }
        if symbol == .history {
            // A dark rim and black hands keep the clock readable on its yellow face in both themes.
            switch pixel {
            case "i": return RecipeStyle.primaryInk
            case "k": return Color(red: 0.08, green: 0.05, blue: 0.03)
            default: return RecipeStyle.primary
            }
        }
        let toolbar = symbol == .account
        switch pixel {
        case "i": return selected || toolbar ? RecipeStyle.accentInk : RecipeStyle.navigationInk
        case "a": return selected || toolbar ? RecipeStyle.navigationAmber : RecipeStyle.navigationDetail
        case "h": return RecipeStyle.navigationHighlight
        default: return selected || toolbar ? RecipeStyle.primary : RecipeStyle.navigationFill
        }
    }
}
