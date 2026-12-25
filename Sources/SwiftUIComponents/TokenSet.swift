import Foundation

/// Design tokens as design tools export them: JSON in the format of the W3C Design Tokens Community Group (2025.10).
///
/// Colors in sRGB and dimensions are read. Tokens of other types may be in the file and are left alone.
public struct TokenSet: Sendable {
    public enum Problem: Error, Equatable {
        case notJSON
        case missing(String)
        /// `{a}` leads to `{b}` and back to `{a}`.
        case circular(String)
        case invalid(String, reason: String)
    }

    private struct Token: @unchecked Sendable {   // `value` comes from JSONSerialization and is never changed
        var type: String?
        var value: Any
    }

    private var tokens: [String: Token] = [:]

    public init(_ json: Data) throws {
        guard let root = try? JSONSerialization.jsonObject(with: json) as? [String: Any] else { throw Problem.notJSON }
        try collect(root, path: [], type: nil)
    }

    private mutating func collect(_ group: [String: Any], path: [String], type inherited: String?) throws {
        let type = group["$type"] as? String ?? inherited
        if let value = group["$value"] {
            tokens[path.joined(separator: ".")] = Token(type: type, value: value)
            return
        }
        for (name, child) in group where !name.hasPrefix("$") {
            guard let child = child as? [String: Any] else {
                throw Problem.invalid((path + [name]).joined(separator: "."), reason: "a token needs a $value")
            }
            try collect(child, path: path + [name], type: type)
        }
    }

    /// These tokens with those of `other` on top, for a dark variant or a brand. References are followed afterwards,
    /// so changing `color.accent` also changes everything that says `{color.accent}`.
    public func overlaid(with other: TokenSet) -> TokenSet {
        var result = self
        result.tokens.merge(other.tokens) { old, new in Token(type: new.type ?? old.type, value: new.value) }
        return result
    }

    public var names: [String] { tokens.keys.sorted() }

    public func color(_ name: String) throws -> RGBA {
        let (value, type) = try resolve(name)
        func invalid(_ reason: String) -> Problem { .invalid(name, reason: reason) }
        guard type == "color" else { throw invalid("is not a color") }
        if let hex = value as? String {   // drafts before 2025 wrote colors this way
            guard let color = RGBA(hex: hex) else { throw invalid("\(hex) is not a color") }
            return color
        }
        guard let object = value as? [String: Any] else { throw invalid("is not a color") }
        guard object["colorSpace"] as? String == "srgb" else { throw invalid("only the color space srgb is supported") }
        guard let parts = object["components"] as? [Any], parts.count == 3 else { throw invalid("needs three components") }
        let numbers = parts.map { $0 as? String == "none" ? 0 : number($0) }
        let alpha = object["alpha"].map(number) ?? 1
        guard let red = numbers[0], let green = numbers[1], let blue = numbers[2], let alpha,
              [red, green, blue, alpha].allSatisfy((0...1).contains) else { throw invalid("components run from 0 to 1") }
        return RGBA(red, green, blue, alpha)
    }

    public func dimension(_ name: String) throws -> Double {
        let (value, type) = try resolve(name)
        guard type == "dimension", let object = value as? [String: Any], let size = number(object["value"]), size >= 0 else {
            throw Problem.invalid(name, reason: "is not a dimension")
        }
        switch object["unit"] as? String {
        case "px": return size
        case "rem": return size * 16
        default: throw Problem.invalid(name, reason: "the unit has to be px or rem")
        }
    }

    private func resolve(_ name: String) throws -> (Any, type: String?) {
        var visited: Set<String> = [], current = name
        while true {
            guard visited.insert(current).inserted else { throw Problem.circular(name) }
            guard let token = tokens[current] else { throw Problem.missing(current) }
            guard let text = token.value as? String, text.hasPrefix("{"), text.hasSuffix("}") else { return (token.value, token.type) }
            current = String(text.dropFirst().dropLast())
        }
    }

    /// JSON has true and false, which Foundation would happily hand out as 1 and 0.
    private func number(_ value: Any?) -> Double? {
        guard let value = value as? NSNumber, CFGetTypeID(value) != CFBooleanGetTypeID() else { return nil }
        return value.doubleValue
    }
}
