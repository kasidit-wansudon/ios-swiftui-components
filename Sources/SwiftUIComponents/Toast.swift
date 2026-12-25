import SwiftUI

public enum Tone: Sendable, CaseIterable {
    case info, success, warning, error

    var symbol: String {
        switch self {
        case .info: "info.circle.fill"
        case .success: "checkmark.circle.fill"
        case .warning: "exclamationmark.triangle.fill"
        case .error: "xmark.octagon.fill"
        }
    }

    func color(_ palette: Palette) -> Color {
        switch self {
        case .info: palette.accent.color
        case .success: palette.success.color
        case .warning: palette.warning.color
        case .error: palette.danger.color
        }
    }

    /// What the symbol says to those who see it.
    var spoken: LocalizedStringKey {
        switch self {
        case .info: "Note"
        case .success: "Done"
        case .warning: "Warning"
        case .error: "Error"
        }
    }
}

public struct NoticeAction {
    public let title: LocalizedStringKey
    public let perform: @MainActor () -> Void
    public init(_ title: LocalizedStringKey, perform: @escaping @MainActor () -> Void) { (self.title, self.perform) = (title, perform) }
}

/// A message inside the page that stays, for example "You are offline".
public struct Banner: View {
    let tone: Tone, message: String, count: Int
    let action: NoticeAction?
    @Themed private var palette
    @Environment(\.theme) private var theme

    public init(_ message: String, tone: Tone = .info, action: NoticeAction? = nil) {
        self.init(message, tone: tone, count: 1, action: action)
    }
    init(_ message: String, tone: Tone, count: Int, action: NoticeAction?) {
        (self.message, self.tone, self.count, self.action) = (message, tone, count, action)
    }

    public var body: some View {
        let shape = RoundedRectangle(cornerRadius: theme.cardRadius, style: .continuous)
        HStack(alignment: .firstTextBaseline, spacing: theme.smallSpace) {
            HStack(alignment: .firstTextBaseline, spacing: theme.smallSpace) {
                Image(systemName: tone.symbol).foregroundStyle(tone.color(palette)).accessibilityLabel(Text(tone.spoken))
                Text(message).foregroundStyle(palette.text.color).frame(maxWidth: .infinity, alignment: .leading)
                if count > 1 { Text(verbatim: "×\(count)").font(.callout.monospacedDigit()).foregroundStyle(palette.textMuted.color) }
            }
            .accessibilityElement(children: .combine)
            if let action {
                Button(action.title, action: action.perform)
                    .buttonStyle(.plain).font(.body.weight(.semibold)).foregroundStyle(palette.accent.color)
                    .frame(minWidth: 44, minHeight: 44).contentShape(Rectangle())
                    .padding(.vertical, -theme.mediumSpace)   // a target of 44 points in a row of normal height
            }
        }
        .padding(theme.mediumSpace)
        .background(palette.surface.color, in: shape)
        .overlay { shape.strokeBorder(palette.border.color, lineWidth: 1) }
    }
}

/// Shows short messages one after the other. Keep one per window and attach it with `.toasts(center)`.
@MainActor public final class ToastCenter: ObservableObject {
    struct Toast: Identifiable {
        let id = UUID()
        let message: String, tone: Tone, action: NoticeAction?
        var count = 1
    }

    @Published private(set) var current: Toast?
    private(set) var waiting: [Toast] = []
    private let clock: any Clock<Duration>
    private let announce: @MainActor (String) -> Void
    private var timer: Task<Void, Never>?
    private var isHeld = false

    public convenience init() { self.init(clock: ContinuousClock(), announce: SwiftUIComponents.announce) }
    init(clock: any Clock<Duration>, announce: @escaping @MainActor (String) -> Void) {
        (self.clock, self.announce) = (clock, announce)
    }

    /// The same message again only counts up, unless it has an action: each "Undo" belongs to a different thing.
    /// Errors go before everything else that waits. When more than five wait, the oldest is left out, but never an error
    /// or a message with an action.
    ///
    /// A message goes away after the time it takes to read it. One with an action stays until it is answered, because
    /// not everybody can reach a button within seconds. Only an error does not wait for that: it is shown at once, and
    /// the message with the action comes back after it.
    public func show(_ message: String, tone: Tone = .info, action: NoticeAction? = nil) {
        let toast = Toast(message: message, tone: tone, action: action)
        func isSame(_ other: Toast) -> Bool { other.message == message && other.tone == tone && other.action == nil && action == nil }
        if let current, isSame(current) {
            self.current!.count += 1
            if !isHeld { startTimer() }
            return
        }
        if let same = waiting.firstIndex(where: isSame) {
            waiting[same].count += 1
            return
        }
        if tone == .error, let current, current.action != nil, current.tone != .error {
            waiting.insert(contentsOf: [toast, current], at: 0)   // no errors wait here, they would have been shown
            return next()
        }
        let position = tone == .error ? waiting.firstIndex { $0.tone != .error } : nil
        waiting.insert(toast, at: position ?? waiting.endIndex)
        if waiting.count > 5, let oldest = waiting.firstIndex(where: { $0.tone != .error && $0.action == nil }) { waiting.remove(at: oldest) }
        if current == nil { next() }
    }

    /// Takes away the message on screen; the next one follows.
    public func dismiss() { next() }

    /// Does nothing when that toast has gone already.
    func dismiss(_ id: UUID) { if current?.id == id { next() } }

    /// Stops the time while a finger or the pointer is on the message.
    func hold() { isHeld = true; timer?.cancel() }
    func release() { isHeld = false; startTimer() }

    private func next() {
        timer?.cancel()
        isHeld = false
        current = waiting.isEmpty ? nil : waiting.removeFirst()
        guard let current else { return }
        announce(current.message)
        startTimer()
    }

    private func startTimer() {
        timer?.cancel()
        guard let current, current.action == nil else { return }
        timer = Task {
            try? await clock.sleep(for: Self.readingTime(current.message))
            if !Task.isCancelled { dismiss(current.id) }
        }
    }

    /// Two seconds to notice it and one for every 15 letters, between 4 and 12 seconds.
    static func readingTime(_ message: String) -> Duration { .seconds(min(12, max(4, 2 + Double(message.count) / 15))) }
}

extension View {
    /// Shows the messages of `center` at the bottom of this view.
    public func toasts(_ center: ToastCenter) -> some View { modifier(ToastLayer(center: center)) }
}

private struct ToastLayer: ViewModifier {
    @ObservedObject var center: ToastCenter
    @GestureState private var isDragging = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.theme) private var theme

    func body(content: Content) -> some View {
        content.overlay(alignment: .bottom) {
            ZStack {
                if let toast = center.current {
                    Banner(toast.message, tone: toast.tone, count: toast.count, action: toast.action.map { action in
                        NoticeAction(action.title) {
                            center.dismiss(toast.id)
                            action.perform()
                        }
                    })
                    .frame(maxWidth: 480)
                    .shadow(color: .black.opacity(0.18), radius: 12, y: 4)
                    .gesture(DragGesture(minimumDistance: 8)
                        .updating($isDragging) { _, dragging, _ in dragging = true }   // also ends when the system takes the touch
                        .onEnded { if $0.translation.height > 16 { center.dismiss(toast.id) } })
                    .onChange(of: isDragging) { $0 ? center.hold() : center.release() }
                    .onHover { $0 ? center.hold() : center.release() }
                    .accessibilityAction(.escape) { center.dismiss(toast.id) }
                    .id(toast.id)
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .padding(theme.largeSpace)
            .animation(.easeOut(duration: 0.2), value: center.current?.id)
        }
    }
}
