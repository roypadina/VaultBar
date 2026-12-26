// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "VaultBar",
    platforms: [
        .macOS(.v14)
    ],
    dependencies: [
        .package(url: "https://github.com/sparkle-project/Sparkle", from: "2.10.0"),
        // The shared look. Exact: a new version may change how the app looks.
        .package(url: "https://github.com/roypadina/PadinaDesignSystem", exact: "0.1.9")
    ],
    targets: [
        .target(
            name: "VaultBarCore"
        ),
        .executableTarget(
            name: "VaultBarApp",
            dependencies: ["VaultBarCore", "PadinaDesignSystem", .product(name: "Sparkle", package: "Sparkle")],
            // Sparkle.framework is embedded in Contents/Frameworks (Scripts/package_app.sh).
            // platform_version: marked as built with the macOS 27 SDK so macOS draws the current controls; still runs on 14.
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks",
                                           "-Xlinker", "-platform_version", "-Xlinker", "macos", "-Xlinker", "14.0", "-Xlinker", "27.0"])]
        ),
        .testTarget(
            name: "VaultBarCoreTests",
            dependencies: ["VaultBarCore"]
        ),
        // The Guide and What's New (GuideKit) tests: they need the app target's GuideContent.
        .testTarget(
            name: "VaultBarAppTests",
            dependencies: ["VaultBarApp"]
        )
    ]
)
