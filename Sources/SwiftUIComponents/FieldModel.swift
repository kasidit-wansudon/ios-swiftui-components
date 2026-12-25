import SwiftUI

/// The text of a field and what is wrong with it.
///
/// It speaks up at the right moment: not while somebody types for the first time, but when they leave the field.
/// After that it follows every key, so a mistake disappears the moment it is repaired.
@MainActor public final class FieldModel: ObservableObject {
    public struct Rule: Sendable {
        /// Returns what to tell the user, or nil when the text is fine.
        public let problem: @Sendable (String) -> String?
        public init(_ problem: @escaping @Sendable (String) -> String?) { self.problem = problem }

        public static func required(_ message: String = String(localized: "This field is required")) -> Rule {
            Rule { $0.allSatisfy(\.isWhitespace) ? message : nil }
        }
        public static func minimum(_ length: Int, _ message: String) -> Rule {
            Rule { !$0.isEmpty && $0.count < length ? message : nil }
        }
        /// Catches typing mistakes. Whether the address exists, only a mail to it can tell.
        public static func email(_ message: String = String(localized: "Enter an address like name@example.com")) -> Rule {
            Rule { $0.isEmpty || $0.wholeMatch(of: /[^@\s]+@[^@\s.]+(\.[^@\s.]+)+/) != nil ? nil : message }
        }
    }

    @Published public var text: String { didSet { if text != oldValue { textChanged() } } }
    @Published public private(set) var problem: String?
    @Published public private(set) var isChecking = false

    private let rules: [Rule]
    private let check: (@Sendable (String) async -> String?)?
    private let clock: any Clock<Duration>
    private var speaksUp = false
    private var running: (task: Task<Bool, Never>, isWaiting: Bool)?
    private var answer: (text: String, problem: String?)?

    /// `check` asks somebody else, for example a server whether a name is taken, after all rules are satisfied. It gets
    /// asked once the user pauses. When it cannot find out, return nil and let the server decide on submission.
    public init(_ text: String = "", rules: [Rule] = [], clock: any Clock<Duration> = ContinuousClock(),
                check: (@Sendable (String) async -> String?)? = nil) {
        (self.text, self.rules, self.clock, self.check) = (text, rules, clock, check)
    }

    /// Call it when the field loses the focus. `FloatingField` does. Passing through an empty field is not a mistake yet.
    public func leave() {
        guard speaksUp || !text.isEmpty else { return }
        speaksUp = true
        problem = brokenRule
        if problem == nil { _ = checkNow() }
    }

    /// Call it before submitting. False also when the text was changed while the check was running.
    public func validate() async -> Bool {
        speaksUp = true
        problem = brokenRule
        guard problem == nil else { return false }
        return await checkNow()?.value ?? (problem == nil)
    }

    /// Validates all fields, so that every mistake shows at once and not one per attempt. False also when a text was
    /// changed meanwhile: what is sent afterwards has to be what was validated.
    public static func validate(_ fields: [FieldModel]) async -> Bool {
        let texts = fields.map(\.text)
        var results: [Bool] = []
        for task in fields.map({ field in Task { await field.validate() } }) { results.append(await task.value) }
        return !results.contains(false) && fields.map(\.text) == texts
    }

    private var brokenRule: String? { rules.lazy.compactMap { [text] in $0.problem(text) }.first }

    private func textChanged() {
        running?.task.cancel()
        (running, isChecking) = (nil, false)
        guard speaksUp else { return }
        problem = brokenRule
        if problem == nil, check != nil { startCheck(after: .milliseconds(400)) }
    }

    /// Nil when there is nothing to wait for; then `problem` is up to date.
    private func checkNow() -> Task<Bool, Never>? {
        guard check != nil else { return nil }
        if let answer, answer.text == text {
            problem = answer.problem
            return nil
        }
        // Tapping "Send" also takes the focus from the field: two calls, one question.
        if let running, !running.isWaiting { return running.task }
        running?.task.cancel()
        return startCheck(after: nil)
    }

    @discardableResult private func startCheck(after pause: Duration?) -> Task<Bool, Never> {
        isChecking = true
        let task = Task { [text] in
            if let pause {
                try? await clock.sleep(for: pause)
                guard !Task.isCancelled else { return false }
                running?.isWaiting = false
            }
            let found = await check?(text)
            guard !Task.isCancelled else { return false }   // an old answer must not replace a newer one
            answer = (text, found)
            (problem, running, isChecking) = (found, nil, false)
            return found == nil
        }
        running = (task, isWaiting: pause != nil)
        return task
    }
}
