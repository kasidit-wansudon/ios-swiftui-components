import SwiftUI

/// A text field whose label moves up when there is something to read below it.
public struct FloatingField: View {
    private let title: LocalizedStringKey
    private let isSecure: Bool
    @ObservedObject private var field: FieldModel
    @FocusState private var isFocused: Bool
    @ScaledMetric(relativeTo: .caption) private var labelDrop: CGFloat = 11
    @Themed private var palette
    @Environment(\.theme) private var theme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    public init(_ title: LocalizedStringKey, _ field: FieldModel, isSecure: Bool = false) {
        (self.title, self.field, self.isSecure) = (title, field, isSecure)
    }

    public var body: some View {
        let floats = isFocused || !field.text.isEmpty
        let shape = RoundedRectangle(cornerRadius: theme.controlRadius, style: .continuous)
        VStack(alignment: .leading, spacing: 4) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.caption)
                    .foregroundStyle((field.problem == nil ? palette.textMuted : palette.danger).color)
                    .scaleEffect(floats ? 1 : 1.35, anchor: .leading)
                    .offset(y: floats ? 0 : labelDrop)
                    .accessibilityHidden(true)
                HStack(spacing: theme.smallSpace) {
                    input
                        .textFieldStyle(.plain)
                        .font(.body)
                        .foregroundStyle(palette.text.color)
                        .tint(palette.accent.color)
                        .focused($isFocused)
                        .accessibilityLabel(spokenLabel)
                    if field.isChecking { ProgressView().controlSize(.small).accessibilityLabel(Text("Checking")) }
                }
            }
            .padding(.horizontal, theme.mediumSpace)
            .padding(.vertical, theme.smallSpace)
            .frame(minHeight: 56)
            .background(palette.surface.color, in: shape)
            .overlay {
                shape.strokeBorder((field.problem != nil ? palette.danger : isFocused ? palette.accent : palette.border).color,
                                   lineWidth: isFocused || field.problem != nil ? 2 : 1)
            }
            .contentShape(shape)
            .onTapGesture { isFocused = true }

            if let problem = field.problem {
                // The symbol says it as well, for people who do not see the difference between the colors.
                Label(problem, systemImage: "exclamationmark.circle.fill")
                    .font(.footnote)
                    .foregroundStyle(palette.danger.color)
                    .accessibilityHidden(true)   // it is part of the field's label
            }
        }
        .animation(reduceMotion ? nil : .easeOut(duration: 0.15), value: floats)
        .onChange(of: isFocused) { if !$0 { field.leave() } }
        .onChange(of: field.problem) { if let problem = $0 { announce(problem) } }
    }

    @ViewBuilder private var input: some View {
        if isSecure { SecureField("", text: $field.text) } else { TextField("", text: $field.text) }
    }

    private var spokenLabel: Text {
        guard let problem = field.problem else { return Text(title) }
        return Text(title) + Text(verbatim: ", ") + Text(problem)
    }
}

/// Makes VoiceOver say something that nobody touched.
@MainActor func announce(_ text: String) {
    #if os(iOS)
    UIAccessibility.post(notification: .announcement, argument: text)
    #elseif os(macOS)
    guard let window = NSApp?.mainWindow else { return }
    NSAccessibility.post(element: window, notification: .announcementRequested,
                         userInfo: [.announcement: text, .priority: NSAccessibilityPriorityLevel.high.rawValue])
    #endif
}
