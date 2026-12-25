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

    @Test func leavingAFieldWithTheKeyboardShowsTheMistake() async throws {
        let mail = FieldModel(rules: [.email("Not an address")]), name = FieldModel()
        let screen = await Screen(VStack { FloatingField("Email", mail); FloatingField("Name", name) })
        let inputs = screen.inputs
        try #require(inputs.count == 2)
        screen.window.makeFirstResponder(inputs[0])
        await screen.refresh()
        mail.text = "mali"
        await screen.refresh()
        #expect(mail.problem == nil)
        screen.window.makeFirstResponder(inputs[1])
        try await screen.wait { mail.problem == "Not an address" }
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

    @Test func samplesOfASkeletonCannotBeClicked() async {
        var clicks = 0
        let sample = Color.blue.frame(width: 200, height: 200).onTapGesture { clicks += 1 }
        await Screen(sample.skeleton(true)).clickCenter()
        #expect(clicks == 0)
        await Screen(sample.skeleton(false)).clickCenter()
        #expect(clicks == 1)
    }

    // MARK: Pixels

    @Test func aSkeletonShowsBarsAndNotTheSample() async {
        let sample = Text(verbatim: "WWWWWWWW").font(.system(size: 60, weight: .black)).foregroundStyle(.black)
        let page = Color.white
        #expect(await Screen(page.overlay { sample.skeleton(false) }).darkest() < 0.1)
        let bars = await Screen(page.overlay { sample.skeleton(true) }).darkest()
        #expect(bars > 0.5 && bars < 0.95)
    }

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

    var inputs: [NSTextField] {
        func fields(in view: NSView) -> [NSTextField] { (view as? NSTextField).map { [$0] } ?? view.subviews.flatMap(fields) }
        return fields(in: host).sorted { $0.convert($0.bounds, to: nil).midY > $1.convert($1.bounds, to: nil).midY }
    }

    /// Windows take clicks only while they are open, so this one opens where nobody sees it.
    func clickCenter() async {
        window.setFrameOrigin(CGPoint(x: -20_000, y: -20_000))
        window.orderFrontRegardless()
        defer { window.orderOut(nil) }
        await refresh()
        for type in [NSEvent.EventType.leftMouseDown, .leftMouseUp] {
            window.sendEvent(NSEvent.mouseEvent(with: type, location: CGPoint(x: host.bounds.midX, y: host.bounds.midY), modifierFlags: [],
                                                timestamp: ProcessInfo.processInfo.systemUptime, windowNumber: window.windowNumber,
                                                context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!)
        }
        await refresh()
    }

    /// Whether the picture has this color in the middle, up to rounding.
    func center(shows color: RGBA) -> Bool {
        let size = host.bounds.size, data = pixels(), offset = (Int(size.height) / 2 * Int(size.width) + Int(size.width) / 2) * 4
        return zip([color.red, color.green, color.blue], 0...).allSatisfy { abs($0 * 255 - Double(data[offset + $1])) <= 1 }
    }

    /// The red part of the darkest pixel, 0 to 1.
    func darkest() -> Double {
        let data = pixels()
        return Double(stride(from: 0, to: data.count, by: 4).map { data[$0] }.min()!) / 255
    }

    private func pixels() -> [UInt8] {
        let size = host.bounds.size
        let context = CGContext(data: nil, width: Int(size.width), height: Int(size.height), bitsPerComponent: 8, bytesPerRow: Int(size.width) * 4,
                                space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        host.displayIgnoringOpacity(host.bounds, in: NSGraphicsContext(cgContext: context, flipped: false))
        return Array(UnsafeRawBufferPointer(start: context.data!, count: Int(size.width * size.height) * 4))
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
