// swift-tools-version:5.9
import PackageDescription

let package = Package(
    name: "ClipStash",
    platforms: [.macOS(.v13)],
    products: [
        .executable(name: "clipstash", targets: ["clipstash"]),
        .executable(name: "ClipStashApp", targets: ["ClipStashApp"]),
        .library(name: "ClipCore", targets: ["ClipCore"]),
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", exact: "2.10.1"),
    ],
    targets: [
        .target(name: "ClipCore", linkerSettings: [.linkedLibrary("sqlite3")]),
        .executableTarget(name: "clipstash", dependencies: ["ClipCore"]),
        .executableTarget(
            name: "ClipStashApp",
            dependencies: ["ClipCore", .product(name: "Sparkle", package: "Sparkle")],
            // Sparkle.framework は bundle.sh が Contents/Frameworks に入れる
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .testTarget(name: "ClipCoreTests", dependencies: ["ClipCore"], resources: [.copy("Scenarios")]),
    ]
)
