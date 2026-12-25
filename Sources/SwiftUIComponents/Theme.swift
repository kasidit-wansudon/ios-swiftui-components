import SwiftUI

/// A color in sRGB, with the arithmetic of the Web Content Accessibility Guidelines.
public struct RGBA: Sendable, Equatable {
    public let red, green, blue, alpha: Double

    public init(_ red: Double, _ green: Double, _ blue: Double, _ alpha: Double = 1) {
        (self.red, self.green, self.blue, self.alpha) = (red, green, blue, alpha)
    }

    /// `#rrggbb` or `#rrggbbaa`.
    public init?(hex: String) {
        let digits = hex.dropFirst()
        guard hex.hasPrefix("#"), [6, 8].contains(digits.count), digits.allSatisfy(\.isHexDigit), let value = UInt64(digits, radix: 16) else { return nil }
        let all = digits.count == 6 ? value << 8 | 0xff : value
        func part(_ shift: UInt64) -> Double { Double(all >> shift & 0xff) / 255 }
        self.init(part(24), part(16), part(8), part(0))
    }

    public var color: Color { Color(.sRGB, red: red, green: green, blue: blue, opacity: alpha) }

    public func over(_ base: RGBA) -> RGBA {
        func mix(_ top: Double, _ bottom: Double) -> Double { top * alpha + bottom * (1 - alpha) }
        return RGBA(mix(red, base.red), mix(green, base.green), mix(blue, base.blue))
    }

    /// 1 for equal colors up to 21 for black on white. A translucent color counts as it looks on `background`.
    public func contrast(on background: RGBA) -> Double {
        let (a, b) = (over(background).luminance, background.luminance)
        return (max(a, b) + 0.05) / (min(a, b) + 0.05)
    }

    private var luminance: Double {
        func linear(_ part: Double) -> Double { part <= 0.04045 ? part / 12.92 : pow((part + 0.055) / 1.055, 2.4) }
        return 0.2126 * linear(red) + 0.7152 * linear(green) + 0.0722 * linear(blue)
    }
}

public struct Palette: Sendable, Equatable {
    public let background, surface, text, textMuted, border: RGBA
    public let accent, onAccent, danger, onDanger, success, warning: RGBA

    init(_ tokens: TokenSet) throws {
        func color(_ name: String) throws -> RGBA { try tokens.color("color.\(name)") }
        /// What lies under other colors. If one could look through it, nobody could tell the contrast on it.
        func opaque(_ name: String) throws -> RGBA {
            let found = try color(name)
            guard found.alpha == 1 else { throw TokenSet.Problem.invalid("color.\(name)", reason: "has to be opaque") }
            return found
        }
        background = try opaque("background"); surface = try opaque("surface")
        text = try color("text"); textMuted = try color("textMuted"); border = try color("border")
        accent = try opaque("accent"); onAccent = try color("onAccent")
        danger = try opaque("danger"); onDanger = try color("onDanger")
        success = try color("success"); warning = try color("warning")
    }

    /// Every pair of colors the components put on each other, with what WCAG 2.1 level AA asks for:
    /// 4.5 for text (1.4.3), 3 for the outline of a field and for symbols (1.4.11).
    var pairs: [(front: String, back: String, contrast: Double, needed: Double)] {
        let backs = [("background", background), ("surface", surface)]
        let texts = [("text", text), ("textMuted", textMuted), ("accent", accent), ("danger", danger)]
        let shapes = [("border", border), ("success", success), ("warning", warning)]
        return backs.flatMap { back in
            texts.map { ($0.0, back.0, $0.1.contrast(on: back.1), 4.5) } + shapes.map { ($0.0, back.0, $0.1.contrast(on: back.1), 3) }
        } + [("onAccent", "accent", onAccent.contrast(on: accent), 4.5), ("onDanger", "danger", onDanger.contrast(on: danger), 4.5)]
    }
}

/// The look of all components, made from design tokens. A theme that people could not read is refused.
public struct Theme: Sendable, Equatable {
    public struct TooFaint: Error, Equatable, CustomStringConvertible {
        public let pairs: [String]
        public var description: String { "Not enough contrast: " + pairs.joined(separator: "; ") }
    }

    public let light, dark: Palette
    public let smallSpace, mediumSpace, largeSpace, controlRadius, cardRadius: CGFloat

    /// `dark` holds only what differs from `light`.
    public init(light: TokenSet, dark: TokenSet) throws {
        self.light = try Palette(light)
        self.dark = try Palette(light.overlaid(with: dark))
        smallSpace = try light.dimension("space.small")
        mediumSpace = try light.dimension("space.medium")
        largeSpace = try light.dimension("space.large")
        controlRadius = try light.dimension("radius.control")
        cardRadius = try light.dimension("radius.card")

        let faint = [("light", self.light), ("dark", self.dark)].flatMap { name, palette in
            palette.pairs.filter { $0.contrast < $0.needed }.map {
                "\(name): \($0.front) on \($0.back) has \(($0.contrast * 100).rounded(.down) / 100), needs \($0.needed)"
            }
        }
        if !faint.isEmpty { throw TooFaint(pairs: faint) }
    }

    /// The built-in theme with your tokens on top: often the accent color is all a brand needs.
    public init(brand: TokenSet, brandDark: TokenSet) throws {
        try self.init(light: Self.lightTokens.overlaid(with: brand), dark: Self.darkTokens.overlaid(with: brandDark))
    }

    public static let standard = try! Theme(light: lightTokens, dark: darkTokens)   // files of this package, covered by its tests

    private static let lightTokens = bundled("light.tokens"), darkTokens = bundled("dark.tokens")
    private static func bundled(_ name: String) -> TokenSet {
        try! TokenSet(Data(contentsOf: Bundle.module.url(forResource: name, withExtension: "json")!))
    }
}

private struct ThemeKey: EnvironmentKey { static let defaultValue = Theme.standard }

extension EnvironmentValues {
    public var theme: Theme {
        get { self[ThemeKey.self] }
        set { self[ThemeKey.self] = newValue }
    }
}

extension View {
    public func theme(_ theme: Theme) -> some View { environment(\.theme, theme) }
}

/// The colors for the appearance a view is shown in: `@Themed private var palette`.
@propertyWrapper public struct Themed: DynamicProperty {
    @Environment(\.theme) private var theme
    @Environment(\.colorScheme) private var scheme
    public init() {}
    public var wrappedValue: Palette { scheme == .dark ? theme.dark : theme.light }
}
