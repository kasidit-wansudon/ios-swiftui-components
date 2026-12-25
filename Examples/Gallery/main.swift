// swift run Gallery                    opens a window (macOS)
// swift run Gallery --pictures docs    writes docs/gallery-light.png and docs/gallery-dark.png
import SwiftUI
#if os(macOS)

let arguments = CommandLine.arguments
if let index = arguments.firstIndex(of: "--pictures"), arguments.count > index + 1 {
    let folder = URL(fileURLWithPath: arguments[index + 1], isDirectory: true)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    for scheme in [ColorScheme.light, .dark] { try await writePicture(scheme, to: folder) }
} else {
    GalleryApp.main()
}

struct GalleryApp: App {
    var body: some Scene {
        WindowGroup("SwiftUI Components") {
            GalleryView().frame(minWidth: 380, idealWidth: 400, minHeight: 760, idealHeight: 820)
                .onAppear {
                    NSApp.setActivationPolicy(.regular)   // started from a terminal, not from a bundle
                    NSApp.activate(ignoringOtherApps: true)
                }
        }
    }
}

/// Draws the gallery in a window that is never put on screen, because text fields cannot be drawn without one.
@MainActor func writePicture(_ scheme: ColorScheme, to folder: URL) async throws {
    NSApplication.shared.setActivationPolicy(.prohibited)
    let size = CGSize(width: 400, height: 700)
    let host = NSHostingView(rootView: GalleryView(posing: true).environment(\.colorScheme, scheme).frame(width: size.width, height: size.height))
    let window = NSWindow(contentRect: CGRect(origin: .zero, size: size), styleMask: .borderless, backing: .buffered, defer: false)
    window.appearance = NSAppearance(named: scheme == .dark ? .darkAqua : .aqua)
    window.contentView = host
    try await Task.sleep(for: .seconds(1))
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(size.width * 2), pixelsHigh: Int(size.height * 2), bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    bitmap.size = size
    host.cacheDisplay(in: host.bounds, to: bitmap)
    let file = folder.appendingPathComponent("gallery-\(scheme == .dark ? "dark" : "light").png")
    try bitmap.representation(using: .png, properties: [:])!.write(to: file)
    print("written \(file.path)")
}
#else
print("The gallery runs on macOS. In an iOS app, show GalleryView().")
#endif
