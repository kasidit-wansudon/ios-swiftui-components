import SwiftUI

extension View {
    /// Shows the shape of this view as grey bars until its content is there. Fill it with sample values meanwhile:
    ///
    ///     ArticleRow(article ?? .sample).skeleton(article == nil)
    ///
    /// The samples cannot be tapped, and VoiceOver says "Loading" instead of reading them.
    public func skeleton(_ isLoading: Bool) -> some View { modifier(Skeleton(isLoading: isLoading)) }
}

private struct Skeleton: ViewModifier {
    let isLoading: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    func body(content: Content) -> some View {
        content
            .redacted(reason: isLoading ? .placeholder : [])
            .allowsHitTesting(!isLoading)
            .accessibilityHidden(isLoading)
            .overlay {
                if isLoading {
                    Group { if reduceMotion { Color.clear } else { Shimmer().mask { content.redacted(reason: .placeholder) } } }
                        .allowsHitTesting(false)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(Text("Loading"))
                        .accessibilityAddTraits(.updatesFrequently)
                }
            }
    }
}

/// A band of light that crosses the view every 1.4 seconds. It follows the time of day, so all rows of a list move together.
private struct Shimmer: View {
    @Themed private var palette

    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 30)) { context in
            let phase = context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 1.4) / 1.4
            GeometryReader { box in
                LinearGradient(colors: [.clear, palette.surface.color.opacity(0.7), .clear], startPoint: .leading, endPoint: .trailing)
                    .frame(width: box.size.width * 0.6)
                    .offset(x: box.size.width * (phase * 1.6 - 0.6))
            }
            .clipped()
        }
    }
}
