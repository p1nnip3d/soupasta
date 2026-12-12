import CoreText
import SwiftUI

enum RecipeStyle {
    private static let fontName: String? = {
        guard let url = Bundle.main.url(forResource: "GolosText", withExtension: "ttf")
            ?? Bundle.main.url(forResource: "GolosText", withExtension: "ttf", subdirectory: "Fonts"),
              let descriptors = CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor],
              let descriptor = descriptors.first else { return nil }
        CTFontManagerRegisterFontsForURL(url as CFURL, .process, nil)
        return CTFontDescriptorCopyAttribute(descriptor, kCTFontNameAttribute) as? String
    }()

    static func font(_ size: CGFloat, relativeTo style: Font.TextStyle = .body, weight: Font.Weight = .regular) -> Font {
        let face = fontName.map { Font.custom($0, size: size, relativeTo: style) } ?? Font.system(style)
        return face.weight(weight)
    }

    static let paper = adaptive(0xf4f0e6, 0x201c17)
    static let surface = adaptive(0xfffdf8, 0x29231d)
    static let line = adaptive(0xe4ddcf, 0x514438)
    static let ink = adaptive(0x302f27, 0xf6eee1)
    static let muted = adaptive(0x6f6e63, 0xc6b8a5)
    static let accent = adaptive(0x843e1b, 0xf2be65)
    static let accentInk = adaptive(0x51270f, 0xffe1a1)
    static let accentSoft = adaptive(0xfaedc9, 0x4d371c)
    static let accentLine = adaptive(0xe5c781, 0x876235)
    static let control = adaptive(0xfcf7eb, 0x3c3024)
    static let panel = adaptive(0xfcf8ed, 0x342b22)
    static let purchase = adaptive(0xf8f2e4, 0x342b22)
    static let purchaseLine = adaptive(0xe9dfc9, 0x514438)
    static let modeTrack = adaptive(0xeff2ea, 0x342b22)
    static let product = adaptive(0xffffff, 0x29231d)
    static let productSelected = adaptive(0xf4f8f3, 0x4d371c)
    static let productSelectedLine = adaptive(0x78977a, 0x876235)
    static let productImage = adaptive(0xf1f4ee, 0x3c3024)
    static let success = adaptive(0x36563e, 0xc4d6a4)
    static let error = adaptive(0xa64e3c, 0xffb396)
    static let navigationInk = adaptive(0x60564b, 0xf5dcc0)
    static let navigationFill = adaptive(0xf8f5e9, 0x9f7551)
    static let navigationDetail = adaptive(0xb8c8a4, 0xd0a760)
    static let navigationHighlight = adaptive(0xfff1bc, 0xf6cd87)
    static let navigationAmber = adaptive(0xd9a249, 0xedb844)
    static let redIconOutline = adaptive(0x8c392f, 0xffb396)
    static let redIconHighlight = Color(uiColor: uiColor(0xffc8ae))
    static let redIconFill = Color(uiColor: uiColor(0xe66c56))
    static let primary = Color(uiColor: uiColor(0xf7c342))
    static let primaryInk = Color(uiColor: uiColor(0x51270f))

    static func gradient(for recipe: Recipe) -> LinearGradient {
        let value = recipe.art ?? recipe.defaultGradient
        let colors = value.split(separator: "#").dropFirst().prefix(2).compactMap { component in
            UInt32(component.prefix(6), radix: 16).map { Color(uiColor: uiColor($0)) }
        }
        return LinearGradient(colors: colors.isEmpty ? [accentSoft, panel] : colors,
                              startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    private static func adaptive(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(uiColor: UIColor { uiColor($0.userInterfaceStyle == .dark ? dark : light) })
    }

    private static func uiColor(_ hex: UInt32) -> UIColor {
        UIColor(red: CGFloat(hex >> 16 & 255) / 255, green: CGFloat(hex >> 8 & 255) / 255,
                blue: CGFloat(hex & 255) / 255, alpha: 1)
    }
}

struct StoreButtonStyle: ButtonStyle {
    var prominent = false
    var selected = false
    var destructive = false
    var showsDisabledState = true
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(RecipeStyle.font(14, relativeTo: .subheadline, weight: .semibold))
            .foregroundStyle(destructive ? Color.red : prominent ? RecipeStyle.primaryInk : RecipeStyle.accentInk)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 12)
            .padding(.vertical, 7)
            .frame(minHeight: 44)
            .modifier(RecipeOutline(surface: prominent ? RecipeStyle.primary
                                     : selected ? RecipeStyle.accentSoft : RecipeStyle.control,
                                    border: prominent || selected ? RecipeStyle.accentLine : RecipeStyle.purchaseLine,
                                    radius: 9))
            .opacity(isEnabled ? (configuration.isPressed ? 0.77 : 1) : (showsDisabledState ? 0.52 : 1))
    }
}

/// Secondary text-like action: no filled capsule, so the primary button stays the only strong call to action.
struct QuietButtonStyle: ButtonStyle {
    var selected = false
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(RecipeStyle.font(14, relativeTo: .subheadline, weight: .semibold))
            .foregroundStyle(RecipeStyle.accentInk)
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(selected ? RecipeStyle.accentSoft : .clear, in: .rect(cornerRadius: 10))
            .contentShape(.rect)
            .opacity(isEnabled ? (configuration.isPressed ? 0.6 : 1) : 0.52)
    }
}

struct RecipeOutline: ViewModifier {
    var surface = RecipeStyle.surface
    var border = RecipeStyle.line
    var radius: CGFloat = 15

    func body(content: Content) -> some View {
        content
            .background(surface, in: .rect(cornerRadius: radius))
            .clipShape(.rect(cornerRadius: radius))
            .overlay {
                RoundedRectangle(cornerRadius: radius).strokeBorder(border, lineWidth: 1)
                    .allowsHitTesting(false)
            }
    }
}
