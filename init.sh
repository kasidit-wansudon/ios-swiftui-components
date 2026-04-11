#!/bin/bash
# init.sh — Scaffold SwiftUI component library
set -e
echo "Scaffolding ios-swiftui-components..."
mkdir -p Sources/SwiftUIComponents/Buttons
mkdir -p Sources/SwiftUIComponents/Inputs
mkdir -p Sources/SwiftUIComponents/Cards
mkdir -p Sources/SwiftUIComponents/Overlays
mkdir -p Sources/SwiftUIComponents/Navigation
mkdir -p Sources/SwiftUIComponents/Tokens
mkdir -p Sources/SwiftUIComponents/Charts
mkdir -p Previews
mkdir -p Tests/SwiftUIComponentsTests

cat > Package.swift << 'EOF'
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
EOF

cat > .gitignore << 'EOF'
.DS_Store
.build/
DerivedData/
.swiftpm/
EOF

echo "✅ ios-swiftui-components scaffold complete!"
echo "Next: open Package.swift in Xcode"
