import Foundation
import Testing
@testable import SwiftUIComponents

private func tokens(_ json: String) throws -> TokenSet { try TokenSet(Data(json.utf8)) }

@Suite struct TokenTests {
    @Test func followsReferencesAndInheritsTypes() throws {
        let set = try tokens("""
            {"base": {"$type": "color", "ink": {"$value": {"colorSpace": "srgb", "components": [0, 0.5, 1], "alpha": 0.5}}},
             "color": {"text": {"$value": "{base.ink}"}, "link": {"$value": "{color.text}"}},
             "gap": {"$type": "dimension", "$value": {"value": 1.5, "unit": "rem"}},
             "motion": {"$type": "duration", "$value": {"value": 100, "unit": "ms"}}}
            """)
        #expect(try set.color("color.link") == RGBA(0, 0.5, 1, 0.5))
        #expect(try set.dimension("gap") == 24)
        #expect(set.names == ["base.ink", "color.link", "color.text", "gap", "motion"])
    }

    @Test func aBrandChangesWhatRefersToItsColor() throws {
        let base = try tokens(##"{"c": {"$type": "color", "accent": {"$value": "#0000ff"}, "link": {"$value": "{c.accent}"}, "text": {"$value": "#111111"}}}"##)
        let brand = try tokens(##"{"c": {"accent": {"$value": "#ff0000"}}}"##)   // says no type; the base knows it
        let set = base.overlaid(with: brand)
        #expect(try set.color("c.link") == RGBA(1, 0, 0))
        #expect(try set.color("c.text") == base.color("c.text"))
        #expect(try base.color("c.link") == RGBA(0, 0, 1))
    }

    @Test(.timeLimit(.minutes(1))) func namesTheMistake() throws {
        let set = try tokens("""
            {"a": {"$type": "color", "$value": "{b}"}, "b": {"$type": "color", "$value": "{a}"}, "gone": {"$type": "color", "$value": "{nowhere}"},
             "size": {"$type": "dimension", "$value": {"value": 4, "unit": "px"}}, "points": {"$type": "dimension", "$value": {"value": 4, "unit": "pt"}},
             "minus": {"$type": "dimension", "$value": {"value": -4, "unit": "px"}}, "yes": {"$type": "dimension", "$value": {"value": true, "unit": "px"}}}
            """)
        #expect(throws: TokenSet.Problem.circular("a")) { try set.color("a") }
        #expect(throws: TokenSet.Problem.missing("nowhere")) { try set.color("gone") }
        #expect(throws: TokenSet.Problem.missing("nothing")) { try set.color("nothing") }
        #expect(throws: TokenSet.Problem.invalid("size", reason: "is not a color")) { try set.color("size") }
        #expect(throws: TokenSet.Problem.invalid("points", reason: "the unit has to be px or rem")) { try set.dimension("points") }
        #expect(throws: TokenSet.Problem.self) { try set.dimension("minus") }
        #expect(throws: TokenSet.Problem.self) { try set.dimension("yes") }
        #expect(throws: TokenSet.Problem.notJSON) { try tokens("{") }
        #expect(throws: TokenSet.Problem.invalid("a.b", reason: "a token needs a $value")) { try tokens(#"{"a": {"b": 4}}"#) }
    }

    @Test(arguments: [#"{"colorSpace": "srgb", "components": [0, 0, 1.2]}"#, #"{"colorSpace": "srgb", "components": [0, 0]}"#,
                      #"{"colorSpace": "oklch", "components": [0.5, 0.1, 200]}"#, #"{"colorSpace": "srgb", "components": [0, 0, 1], "alpha": 2}"#,
                      ##""#12345""##, ##""#12345g""##, ##""#+12345""##, #""red""#])
    func refusesColorsItWouldShowWrongly(value: String) throws {
        let set = try tokens(#"{"c": {"$type": "color", "$value": \#(value)}}"#)
        #expect(throws: TokenSet.Problem.self) { try set.color("c") }
    }
}

@Suite struct ThemeTests {
    @Test func contrastAgreesWithTheGuidelines() throws {
        let white = RGBA(1, 1, 1), black = RGBA(0, 0, 0)
        #expect(abs(black.contrast(on: white) - 21) < 1e-9 && abs(white.contrast(on: black) - 21) < 1e-9)
        #expect(white.contrast(on: white) == 1)
        // #767676 is known as the lightest grey that passes on white; #777777 fails.
        #expect(try #require(RGBA(hex: "#767676")).contrast(on: white) >= 4.5)
        #expect(try #require(RGBA(hex: "#777777")).contrast(on: white) < 4.5)
        // Half transparent black on white is seen as grey.
        #expect(abs(RGBA(0, 0, 0, 0.5).contrast(on: white) - RGBA(0.5, 0.5, 0.5).contrast(on: white)) < 1e-9)
    }

    @Test func theBuiltInThemeCanBeRead() throws {
        for palette in [Theme.standard.light, Theme.standard.dark] {
            #expect(palette.pairs.count == 16)
            for pair in palette.pairs { #expect(pair.contrast >= pair.needed, "\(pair.front) on \(pair.back)") }
        }
        #expect(Theme.standard.light != Theme.standard.dark)
        for color in Avatar.backdrops { #expect(RGBA(1, 1, 1).contrast(on: color) >= 4.5) }
    }

    @Test func noPairIsLeftOut() throws {
        let names = ["background", "surface", "text", "textMuted", "border", "accent", "onAccent", "danger", "onDanger", "success", "warning"]
        let fog = try tokens(#"{"color": {\#(names.map { ##""\##($0)": {"$value": "#808080"}"## }.joined(separator: ", "))}}"#)
        let texts = ["text", "textMuted", "accent", "danger"], shapes = ["border", "success", "warning"]
        let expected = ["background", "surface"].flatMap { back in
            texts.map { "light: \($0) on \(back) has 1.0, needs 4.5" } + shapes.map { "light: \($0) on \(back) has 1.0, needs 3.0" }
        } + ["light: onAccent on accent has 1.0, needs 4.5", "light: onDanger on danger has 1.0, needs 4.5"]
        let refusal = #expect(throws: Theme.TooFaint.self) { try Theme(brand: fog, brandDark: tokens("{}")) }
        #expect(refusal?.pairs == expected)

        for name in ["text", "textMuted", "border", "success", "warning"] {   // each one alone, too
            let white = try tokens(##"{"color": {"\##(name)": {"$value": "#ffffff"}}}"##)
            let refusal = #expect(throws: Theme.TooFaint.self) { try Theme(brand: white, brandDark: tokens("{}")) }
            #expect(refusal?.pairs.count == 2 && refusal?.pairs.allSatisfy { $0.hasPrefix("light: \(name) on ") } == true)
        }
    }

    @Test func refusesABrandThatNobodyCanRead() throws {
        let yellow = try tokens(##"{"color": {"accent": {"$value": "#ffd500"}}}"##), none = try tokens("{}")
        let refusal = #expect(throws: Theme.TooFaint.self) { try Theme(brand: yellow, brandDark: none) }
        #expect(refusal?.pairs.count == 3)   // as text on both backgrounds, and white on it
        #expect(refusal?.pairs.allSatisfy { $0.hasPrefix("light: ") } == true)

        for name in ["background", "surface", "accent", "danger"] {
            let glass = try tokens(##"{"color": {"\##(name)": {"$value": "#00000080"}}}"##)
            #expect(throws: TokenSet.Problem.invalid("color.\(name)", reason: "has to be opaque")) { try Theme(brand: glass, brandDark: none) }
        }

        let fixed = try tokens(##"{"color": {"accent": {"$value": "#7a5c00"}}}"##)
        let theme = try Theme(brand: fixed, brandDark: yellow)
        #expect(theme.light.accent == RGBA(hex: "#7a5c00") && theme.dark.accent == RGBA(hex: "#ffd500"))
        #expect(theme.light.text == Theme.standard.light.text)
    }
}
