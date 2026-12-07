// swift-tools-version: 6.0
import PackageDescription

#if os(Linux)

// Search on Linux. The same browser, the same engine — WebKit, as WebKitGTK
// serves it here — and as much of the same source as compiles on both: the
// files under Sources/SearchLinux/Core are the Mac's own, linked in rather
// than copied, so a change upstream is a change here (see LINUX.md).
//
// Declared on its own: `swift build` on Linux should build the browser, not
// try and fail at a SwiftUI target, and a Mac build should not know this
// branch exists.
let package = Package(
    name: "Search",
    products: [
        .executable(name: "search", targets: ["SearchLinux"]),
    ],
    targets: [
        // GTK 4 and WebKitGTK 6.0, as they are. No wrapper package: the
        // whole point of this app is staying small.
        //
        // One pkg-config module names both: webkitgtk-6.0 requires gtk4, so
        // its flags carry GTK's own, and a system missing either is told
        // which package to install rather than shown a header error.
        .systemLibrary(
            name: "CWebKitGTK",
            path: "Sources/CWebKitGTK",
            pkgConfig: "webkitgtk-6.0",
            providers: [
                .apt(["libwebkitgtk-6.0-dev"]),
                .yum(["webkitgtk6.0-devel"]),
            ]
        ),
        .executableTarget(
            name: "SearchLinux",
            dependencies: ["CWebKitGTK"],
            path: "Sources/SearchLinux",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
    ]
)

#else

let package = Package(
    name: "Search",
    platforms: [.macOS(.v14)],
    products: [
        .executable(name: "Search", targets: ["Search"]),
        // A developer tools package: downloaded on request, never in the
        // app (build.sh devtools, DevToolsPackages.swift).
        .library(name: "DevToolsLite", type: .dynamic, targets: ["DevToolsLite"]),
        .library(name: "DevToolsFull", type: .dynamic, targets: ["DevToolsFull"]),
    ],
    targets: [
        // What Search and a developer tools package say to each other.
        .target(
            name: "SearchPluginAPI",
            path: "Sources/SearchPluginAPI",
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .target(
            name: "DevToolsLite",
            dependencies: ["SearchPluginAPI"],
            path: "Sources/DevToolsLite",
            // What build.sh puts in the feed for it, not code.
            exclude: ["package.json"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Developer Tools Full: the Chrome-style panels. Its Lighthouse,
        // Recorder and device toolbar are Lite's, the same sources compiled
        // into each (Sources/DevToolsShared, linked in as Shared/).
        .target(
            name: "DevToolsFull",
            dependencies: ["SearchPluginAPI"],
            path: "Sources/DevToolsFull",
            exclude: ["package.json"],
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        .executableTarget(
            name: "Search",
            dependencies: ["SearchPluginAPI"],
            path: "Sources/Search",
            // Same reasoning as the canvas app next door: the whole interface is
            // main-thread by nature, and Swift 6's strict isolation buys nothing
            // here but ceremony.
            swiftSettings: [.swiftLanguageMode(.v5)]
        ),
        // Test-only: keeps every window the unit tests make off the screen.
        .target(
            name: "NoWindows",
            path: "Tests/NoWindows",
            linkerSettings: [.linkedFramework("AppKit")]
        ),
        .testTarget(
            name: "SearchTests",
            dependencies: ["Search", "NoWindows"],
            path: "Tests/SearchTests",
            swiftSettings: [.swiftLanguageMode(.v5)]
        )
    ]
)

#endif
