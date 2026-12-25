import SwiftUI

public enum ButtonKind: Sendable, CaseIterable { case primary, secondary, destructive }

/// The look alone, for a `Button`, `Link`, `Menu` or `NavigationLink`: `.buttonStyle(ComponentButtonStyle(.secondary))`.
public struct ComponentButtonStyle: ButtonStyle {
    private let kind: ButtonKind
    private let busy: Bool

    public init(_ kind: ButtonKind = .primary) { self.init(kind, busy: false) }
    init(_ kind: ButtonKind, busy: Bool) { (self.kind, self.busy) = (kind, busy) }

    public func makeBody(configuration: Configuration) -> some View { Face(kind: kind, busy: busy, configuration: configuration) }

    private struct Face: View {
        let kind: ButtonKind
        let busy: Bool
        let configuration: Configuration
        @Themed private var palette
        @Environment(\.theme) private var theme
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            let shape = RoundedRectangle(cornerRadius: theme.controlRadius, style: .continuous)
            let (fill, ink): (Color, Color) = switch kind {
            case .primary: (palette.accent.color, palette.onAccent.color)
            case .secondary: (.clear, palette.accent.color)
            case .destructive: (palette.danger.color, palette.onDanger.color)
            }
            configuration.label
                .font(.body.weight(.semibold))
                .multilineTextAlignment(.center)
                .opacity(busy ? 0 : 1)   // keeps its place, so the button does not change its width
                .overlay { if busy { ProgressView().controlSize(.small).tint(ink) } }
                .foregroundStyle(ink)
                .padding(.horizontal, theme.largeSpace)
                .padding(.vertical, theme.smallSpace)
                .frame(minWidth: 44, minHeight: 44)
                .background(fill, in: shape)
                .overlay { if kind == .secondary { shape.strokeBorder(ink, lineWidth: 1.5) } }
                .overlay { if configuration.isPressed { shape.fill(palette.text.color.opacity(0.15)) } }
                .contentShape(shape)
                .opacity(isEnabled ? 1 : 0.45)
        }
    }
}

/// A button for work that takes time. A second tap while the work runs does nothing, so an order is sent once.
public struct ActionButton: View {
    private let title: LocalizedStringKey
    private let kind: ButtonKind
    private let action: @MainActor () async -> Void
    @StateObject private var work = ButtonWork()

    public init(_ title: LocalizedStringKey, kind: ButtonKind = .primary, action: @escaping @MainActor () async -> Void) {
        (self.title, self.kind, self.action) = (title, kind, action)
    }

    public var body: some View {
        // Not disabled while it runs: VoiceOver would jump away from it, and a dimmed button says "you may not".
        Button(role: kind == .destructive ? .destructive : nil) { work.start(action) } label: { Text(title) }
            .buttonStyle(ComponentButtonStyle(kind, busy: work.showsSpinner))
            .accessibilityLabel(Text(title))
            .accessibilityValue(work.isRunning ? Text("In progress") : Text(verbatim: ""))
    }
}

/// Runs one action at a time. The spinner appears only when the work takes noticeable time and then stays long enough
/// to be seen, because one that flashes up for an instant looks like a fault.
@MainActor final class ButtonWork: ObservableObject {
    @Published private(set) var isRunning = false
    @Published private(set) var showsSpinner = false
    private let clock: any Clock<Duration>

    nonisolated init(clock: any Clock<Duration> = ContinuousClock()) { self.clock = clock }

    /// The work goes on when the button leaves the screen: closing a sheet must not cut off a payment.
    func start(_ action: @escaping @MainActor () async -> Void) {
        guard !isRunning else { return }
        isRunning = true
        let spinner = Task {
            try? await clock.sleep(for: .milliseconds(200))
            guard !Task.isCancelled else { return }
            showsSpinner = true
            try? await clock.sleep(for: .milliseconds(400))
        }
        Task {
            await action()
            if !showsSpinner { spinner.cancel() }
            await spinner.value
            (isRunning, showsSpinner) = (false, false)
        }
    }
}
