// swift-tools-version: 5.10
import PackageDescription

// Swift Package for ios-swiftui-components
let package = Package(
    name: "SwiftUIComponents",
    platforms: [.iOS(.v16), .macOS(.v13)],
    products: [
        .library(name: "SwiftUIComponents", targets: ["SwiftUIComponents"]),
    ],
    targets: [
        .target(name: "SwiftUIComponents", path: "Sources/SwiftUIComponents"),
        .testTarget(name: "SwiftUIComponentsTests",
                    dependencies: ["SwiftUIComponents"],
                    path: "Tests/SwiftUIComponentsTests"),
    ]
)
