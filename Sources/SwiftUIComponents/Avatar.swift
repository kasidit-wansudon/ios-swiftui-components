import SwiftUI

/// A person's picture, or their initials while it loads and when there is none.
public struct Avatar: View {
    private let name: String
    private let picture: URL?
    @ScaledMetric private var size: CGFloat
    @Environment(\.redactionReasons) private var redaction
    @Themed private var palette

    public init(_ name: String, picture: URL? = nil, size: CGFloat = 40) {
        (self.name, self.picture) = (name, picture)
        _size = ScaledMetric(wrappedValue: size)
    }

    public var body: some View {
        AsyncImage(url: picture) { phase in
            if redaction.contains(.placeholder) {
                palette.text.color.opacity(0.16)
            } else if let image = phase.image {
                image.resizable().scaledToFill()
            } else {
                Text(verbatim: Self.initials(of: name))
                    .font(.system(size: size * 0.4, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Self.backdrop(of: name).color)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(verbatim: name))
        .accessibilityAddTraits(.isImage)
    }

    /// The first letters of the first and the last word. Thai and Lao write some vowels before the consonant they
    /// follow in speech; the initial is the consonant. Chinese, Japanese and Korean names give one character.
    static func initials(of name: String) -> String {
        let words = name.split { !($0.isLetter || $0.isNumber || $0 == "'" || $0 == "’") }
        func initial(_ word: Substring) -> String? {
            let scalars = word.unicodeScalars.drop { (0x0E40...0x0E44).contains($0.value) || (0x0EC0...0x0EC4).contains($0.value) }
            guard let scalar = scalars.first else { return nil }
            // Thai marks above and below belong to the syllable, not to the initial. Elsewhere É stays É.
            return (0x0E00...0x0EFF).contains(scalar.value) ? String(scalar) : word.first { $0.isLetter || $0.isNumber }?.uppercased()
        }
        guard let first = words.first, let start = initial(first) else { return "?" }
        guard words.count > 1, let end = initial(words.last!), !isIdeographic(first) else { return start }
        return start + end
    }

    private static func isIdeographic(_ word: Substring) -> Bool {
        word.unicodeScalars.first.map { $0.properties.isIdeographic || (0x3040...0x30FF).contains($0.value) || (0xAC00...0xD7A3).contains($0.value) } ?? false
    }

    /// The same color for the same name on every device and after every start, which `hashValue` does not promise.
    static func backdrop(of name: String) -> RGBA {
        let hash = name.precomposedStringWithCanonicalMapping.utf8.reduce(UInt32(2_166_136_261)) { ($0 ^ UInt32($1)) &* 16_777_619 }
        return backdrops[Int(hash % UInt32(backdrops.count))]
    }

    nonisolated static let backdrops = ["#0b6660", "#8a3b12", "#2f5d8a", "#7a3e6b", "#4d6222", "#5b4b9a", "#9a2f3f", "#3f5a64"].map { RGBA(hex: $0)! }
}
