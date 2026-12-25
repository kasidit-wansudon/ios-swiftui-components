// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "SwiftUIComponents",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "SwiftUIComponents", targets: ["SwiftUIComponents"]),
    ],
    targets: [
        .target(name: "SwiftUIComponents", resources: [.process("Tokens")]),
        .executableTarget(name: "Gallery", dependencies: ["SwiftUIComponents"], path: "Examples/Gallery"),
        .testTarget(name: "SwiftUIComponentsTests", dependencies: ["SwiftUIComponents"]),
    ]
)
