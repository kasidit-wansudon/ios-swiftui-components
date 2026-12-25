import SwiftUI

/// A number on a colored dot, `99+` when it gets too wide. Nothing for zero.
public struct CountBadge: View {
    private let count: Int
    @Themed private var palette

    public init(_ count: Int) { self.count = count }

    static func text(_ count: Int) -> String? { count <= 0 ? nil : count > 99 ? "99+" : "\(count)" }

    public var body: some View {
        if let text = Self.text(count) {
            Text(verbatim: text)
                .font(.caption2.weight(.bold).monospacedDigit())
                .foregroundStyle(palette.onDanger.color)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .frame(minWidth: 18)
                .background(palette.danger.color, in: Capsule())
                .fixedSize()
                .accessibilityLabel(Text("\(count) new"))
        }
    }
}

public struct TabItem<ID: Hashable>: Identifiable {
    public let id: ID
    let title: String, symbol: String, badge: Int

    public init(_ id: ID, title: String, symbol: String, badge: Int = 0) {
        (self.id, self.title, self.symbol, self.badge) = (id, title, symbol, badge)
    }
}

/// A tab bar with badges. Put it into `.safeAreaInset(edge: .bottom)` of the page.
public struct BadgedTabBar<ID: Hashable>: View {
    @Binding private var selection: ID
    private let items: [TabItem<ID>]
    private let onReselect: (ID) -> Void
    @Namespace private var marker
    @Themed private var palette
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    /// `onReselect` is called for a tap on the tab that is open already, which usually scrolls its page to the top.
    public init(selection: Binding<ID>, items: [TabItem<ID>], onReselect: @escaping (ID) -> Void = { _ in }) {
        (self._selection, self.items, self.onReselect) = (selection, items, onReselect)
    }

    public var body: some View {
        HStack(alignment: .top, spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                let isSelected = item.id == selection
                Button { isSelected ? onReselect(item.id) : (selection = item.id) } label: {
                    VStack(spacing: 3) {
                        ZStack {
                            if isSelected {
                                Capsule().fill(palette.accent.color).frame(height: 3).matchedGeometryEffect(id: "marker", in: marker)
                            }
                        }
                        .frame(width: 28, height: 3)
                        Image(systemName: item.symbol)
                            .font(.title3)
                            .frame(height: 26)
                            .overlay(alignment: .topTrailing) { CountBadge(item.badge).alignmentGuide(.trailing) { $0[.leading] + 9 } }
                        Text(item.title).font(.caption2).lineLimit(1)
                    }
                    .foregroundStyle((isSelected ? palette.accent : palette.textMuted).color)
                    .frame(maxWidth: .infinity, minHeight: 49)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(Text(verbatim: item.title))
                .accessibilityValue(item.badge > 0 ? Text("\(item.badge) new") : Text(verbatim: ""))
                .accessibilityHint(Text("Tab \(index + 1) of \(items.count)"))
                .accessibilityAddTraits(isSelected ? [.isButton, .isSelected] : .isButton)
                .accessibilityAction { isSelected ? onReselect(item.id) : (selection = item.id) }
            }
        }
        .padding(.bottom, 4)
        .animation(reduceMotion ? nil : .spring(response: 0.3, dampingFraction: 0.85), value: selection)
        .background(alignment: .top) { palette.border.color.opacity(0.5).frame(height: 0.5) }
        .background(palette.surface.color)
        .accessibilityElement(children: .contain)
    }
}
