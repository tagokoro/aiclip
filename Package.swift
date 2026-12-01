// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "AIClipboard",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "aiclip", targets: ["aiclip"]),
        .executable(name: "AIClipboardApp", targets: ["AIClipboardApp"]),
        .library(name: "ClipCore", targets: ["ClipCore"]),
    ],
    targets: [
        .target(name: "ClipCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .executableTarget(name: "aiclip", dependencies: ["ClipCore"]),
        .executableTarget(name: "AIClipboardApp", dependencies: ["ClipCore"]),
        .testTarget(name: "ClipCoreTests", dependencies: ["ClipCore"], resources: [.copy("Scenarios")]),
    ]
)
