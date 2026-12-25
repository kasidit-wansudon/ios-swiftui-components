import AppKit
import SwiftUI
import Testing
@testable import SwiftUIComponents

/// The views as they come out: what VoiceOver is given, and the pixels.
@MainActor @Suite(.serialized) struct ScreenTests {
    @Test func voiceOverHearsTheMistakeWithTheField() async throws {
        let field = FieldModel("mali", rules: [.email("Not an address")])
        let screen = await Screen(FloatingField("Email", field))
        #expect(screen.elements.map(\.label) == ["Email"])       // and not a second time for the visible label
        field.leave()
        await screen.refresh()
        #expect(screen.elements.map(\.label) == ["Email, Not an address"])
        #expect(screen.elements.first?.role == "AXTextField")
    }

    @Test func aButtonThatWorksSaysSoAndKeepsItsSize() async throws {
        let order = Reply<Void>()
        let screen = await Screen(ActionButton("Send order") { await order.get() })
        let before = try #require(screen["Send order"])
        #expect(before.value == "" && before.size.height >= 44)
        for _ in 0..<3 { try #require(screen["Send order"]).press() }
        try await screen.wait { screen["Send order"]?.value == "In progress" }
        try await Task.sleep(for: .milliseconds(400))             // long enough for the spinner
        #expect(order.asked == 1)
        #expect(screen["Send order"]?.size == before.size)
        await order.answer(())
        try await screen.wait { screen["Send order"]?.value == "" }
    }

    @Test func tabsTellPlaceNewsAndSelection() async throws {
        final class Model: ObservableObject { @Published var tab = 1; var again: [Int] = [] }
        struct Page: View {
            @ObservedObject var model: Model
            var body: some View {
                BadgedTabBar(selection: $model.tab, items: [TabItem(1, title: "Home", symbol: "house"), TabItem(2, title: "Inbox", symbol: "tray", badge: 128)]) {
                    model.again.append($0)
                }
            }
        }
        let model = Model(), screen = await Screen(Page(model: model))
        let inbox = try #require(screen["Inbox"])
        #expect(inbox.value == "128 new" && inbox.hint == "Tab 2 of 2" && !inbox.selected)
        #expect(screen["Home"]?.selected == true)
        inbox.press()
        try await screen.wait { screen["Inbox"]?.selected == true }
        #expect(model.tab == 2 && screen["Home"]?.selected == false && model.again.isEmpty)
        screen["Inbox"]?.press()
        #expect(model.again == [2])
    }

    @Test func aToastCanBeAnsweredOnce() async throws {
        let center = ToastCenter()
        var undone = 0
        let screen = await Screen(Color.clear.toasts(center))
        center.show("Archived", action: NoticeAction("Undo") { undone += 1 })
        center.show("Next")
        try await screen.wait { screen["Undo"] != nil }
        #expect(screen.elements.contains { $0.value == "Note, Archived" })
        let undo = try #require(screen["Undo"])
        undo.press()
        #expect(undone == 1 && center.current?.message == "Next")
    }

    @Test func samplesOfASkeletonAreNotRead() async {
        let loading = await Screen(Button("Sample title") {}.skeleton(true))
        #expect(loading.elements.map(\.label) == ["Loading"])
        let done = await Screen(Button("Real title") {}.skeleton(false))
        #expect(done.elements.map(\.label) == ["Real title"])
    }

    @Test func aPersonIsReadByNameAndABadgeAsNews() async {
        let screen = await Screen(HStack { Avatar("Mali Saetang"); CountBadge(120); CountBadge(0) })
        #expect(screen.elements.map { $0.label + $0.value } == ["Mali Saetang", "120 new"])
    }

    // MARK: Pixels

    @Test func theThemeReachesTheScreen() async throws {
        let brand = try TokenSet(Data(##"{"color": {"accent": {"$value": "#0000c0"}}}"##.utf8))
        let theme = try Theme(brand: brand, brandDark: TokenSet(Data("{}".utf8)))
        let button = Button {} label: { Color.clear.frame(width: 200, height: 200) }.buttonStyle(ComponentButtonStyle())
        #expect(await Screen(button.theme(theme)).center(shows: RGBA(0, 0, 192.0 / 255)))
        #expect(await Screen(button.theme(theme), scheme: .dark).center(shows: Theme.standard.dark.accent))
        #expect(await Screen(button).center(shows: Theme.standard.light.accent))
        let delete = Button {} label: { Color.clear.frame(width: 200, height: 200) }.buttonStyle(ComponentButtonStyle(.destructive))
        #expect(await Screen(delete, scheme: .dark).center(shows: Theme.standard.dark.danger))
    }
}

@MainActor struct Screen {
    struct Element { let role: String, label: String, value: String, hint: String, selected: Bool, size: CGSize
        fileprivate let node: NSObject
        func press() { _ = node.perform(NSSelectorFromString("accessibilityPerformPress")) }
    }
    let window: NSWindow, host: NSView

    init(_ view: some View, scheme: ColorScheme = .light, size: CGSize = CGSize(width: 400, height: 500)) async {
        // SwiftUI builds the tree only when an assistive technology is there. This is how VoiceOver introduces itself.
        NSApplication.shared.perform(NSSelectorFromString("accessibilitySetValue:forAttribute:"), with: true, with: "AXEnhancedUserInterface")
        host = NSHostingView(rootView: view.environment(\.colorScheme, scheme).frame(width: size.width, height: size.height))
        window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = host
        await refresh()
    }

    func refresh() async {
        host.layoutSubtreeIfNeeded()
        try? await Task.sleep(for: .milliseconds(150))
    }

    func wait(_ condition: () -> Bool) async throws {
        for _ in 0..<100 where !condition() { try await Task.sleep(for: .milliseconds(50)) }
        #expect(condition())
    }

    subscript(label: String) -> Element? { elements.first { $0.label == label } }

    /// Whether the picture has this color in the middle, up to rounding.
    func center(shows color: RGBA) -> Bool {
        let size = host.bounds.size
        let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: 0,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        host.displayIgnoringOpacity(host.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
        guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else { return false }
        let offset = Int(size.height) / 2 * context.bytesPerRow + Int(size.width) / 2 * 4
        return zip([color.red, color.green, color.blue], 0...).allSatisfy { abs($0 * 255 - Double(data[offset + $1])) <= 1 }
    }

    /// What can be reached, without the groups around it.
    var elements: [Element] {
        var found: [Element] = []
        func walk(_ node: NSObject) {
            func read(_ key: String) -> Any? { node.responds(to: NSSelectorFromString(key)) ? node.value(forKey: key) : nil }
            func text(_ key: String) -> String { read(key).map { "\($0)" } ?? "" }
            found.append(Element(role: text("accessibilityRole"), label: text("accessibilityLabel"), value: text("accessibilityValue"),
                                 hint: text("accessibilityHelp"), selected: node.value(forKey: "accessibilitySelected") as? Bool ?? false,
                                 size: (read("accessibilityFrame") as? CGRect)?.size ?? .zero, node: node))
            (read("accessibilityChildren") as? [NSObject])?.forEach(walk)
        }
        walk(host)
        return found.filter { $0.role != "AXGroup" }
    }
}
