# ios-swiftui-components

SwiftUI components for the moments that are easy to get wrong: a button that is tapped twice, a form that complains
while you are still typing, a message that is gone before you have read it. Colors and spacing come from design
tokens, and a theme with too little contrast is refused before anybody sees it.

<p>
  <img src="docs/gallery-light.png" width="380" alt="All components, light">
  <img src="docs/gallery-dark.png" width="380" alt="All components, dark">
</p>

## See it

```bash
git clone https://github.com/kasidit-wansudon/ios-swiftui-components
cd ios-swiftui-components
swift run Gallery
```

This opens the page above as a window on a Mac. `swift run Gallery --pictures docs` draws the two pictures.

For an app (iOS 16, macOS 13, Swift 6) add the package by its URL and the branch `main`; there are no tagged versions.

## A form

```swift
import SwiftUI
import SwiftUIComponents

struct SignUp: View {
    @StateObject private var email = FieldModel(rules: [.required(), .email()])
    @StateObject private var name = FieldModel(rules: [.required()]) { name in
        await server.isTaken(name) ? "This name is taken" : nil
    }
    @StateObject private var toasts = ToastCenter()

    var body: some View {
        VStack {
            FloatingField("Email", email)
            FloatingField("User name", name)
            ActionButton("Create account") {
                guard await FieldModel.validate([email, name]) else { return }
                await server.signUp(email.text, name.text)
                toasts.show("Account created", tone: .success)
            }
        }
        .toasts(toasts)
    }
}
```

| Component | What it takes care of |
|---|---|
| `ActionButton` | Runs async work once, however often it is tapped. The spinner comes after 0.2 s and stays at least 0.4 s, so it never flickers; the width does not change. `ComponentButtonStyle` gives the look to other buttons and links. |
| `FloatingField`, `FieldModel` | Mistakes show when the field is left and disappear while they are repaired. A question to the server waits for a pause in typing, and a late answer about an old text is ignored. `FieldModel.validate` says no when any field was changed while it waited. |
| `ToastCenter`, `Banner` | One message at a time, for as long as it takes to read. Errors go first and repeated messages are counted. One with a button ("Undo") waits for its answer and steps aside only for an error. |
| `BadgedTabBar`, `CountBadge` | `99+`, and a callback for a tap on the open tab. |
| `.skeleton(isLoading)` | Turns any view into its own placeholder. |
| `Avatar` | Picture or initials, also for Thai (เกศินี is ก, not เ) and East Asian names. A name has the same color on every device. |

VoiceOver gets the mistake together with the name of its field, "In progress" from a working button, "3 new" and
"Tab 2 of 3" from the tab bar, and one "Loading" in place of sample texts. With Reduce Motion the shimmer and the
movements stop.

## Your brand

Tokens are JSON files in the [format of the W3C community group](https://www.designtokens.org/tr/2025.10/format/),
which design tools can export. Often one color is enough:

```swift
let brand = try TokenSet(Data(contentsOf: file))          // {"color": {"accent": {"$value": "#7a3e6b"}}}
let brandDark = try TokenSet(Data(contentsOf: darkFile))
ContentView().theme(try Theme(brand: brand, brandDark: brandDark))
```

`Theme` checks all pairs of colors the components use against WCAG 2.1 AA, 4.5 for text and 3 for outlines and
symbols, and throws if one fails. Background, surface, accent and danger have to be opaque, because nobody can tell the
contrast on a color that shows what is behind it. For a yellow accent, `#ffd500`:

```
Not enough contrast: light: accent on background has 1.3, needs 4.5; light: accent on surface has 1.42, needs 4.5; …
```

[light.tokens.json](Sources/SwiftUIComponents/Tokens/light.tokens.json) lists all names. In your own views,
`@Themed var palette` gives the colors for light or dark.

## Limits

- **Not yet run on a phone.** The package compiles for iOS devices; everything else was seen and tested on macOS.
  Dynamic Type, the keyboard and VoiceOver itself were never tried on iOS.
- Pulling a toast down to remove it has no automatic test.
- Contrast is checked for the theme. That is one part of WCAG, not a claim that an app made with it conforms.
- From token files, sRGB colors and dimensions in `px` or `rem` are used. References in braces work; `$ref`,
  `$extends` and other color spaces do not.
- Text follows the system's text styles, so there are no tokens for fonts.
- The few built-in words ("In progress", "Loading", "Enter an address like …") are English. They are looked up in
  your app's string catalog first.
- No sheets, alerts, navigation bars or charts: SwiftUI and Swift Charts have good ones.

## Tests

```bash
swift test
```

Time is a clock that the tests move by hand, so "three seconds later" takes no time and always comes out the same.
Other tests read the accessibility tree that SwiftUI builds for VoiceOver, press the buttons through it, and compare
the drawn pixels with the theme.

MIT License
