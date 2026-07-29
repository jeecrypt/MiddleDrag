// swift-tools-version:6.0

import PackageDescription

let package = Package(
    name: "MiddleDragShift2",
    platforms: [.macOS("15.0")],
    products: [
        .executable(name: "MiddleDragShift2", targets: ["MiddleDragShift2"])
    ],
    dependencies: [
        .package(url: "https://github.com/getsentry/sentry-cocoa.git", from: "9.1.0"),
    ],
    targets: [
        .executableTarget(
            name: "MiddleDragShift2",
            dependencies: [
                .product(name: "Sentry", package: "sentry-cocoa"),
            ],
            path: "MiddleDrag",
            exclude: [
                "Assets.xcassets",
                "Info.plist",
                "MiddleDrag.entitlements",
                "MiddleDragDebug.entitlements",
                "MiddleDragTests",
                "Utilities/UpdateManager.swift",
            ],
            linkerSettings: [
                .unsafeFlags(["-F/System/Library/PrivateFrameworks"]),
                .linkedFramework("MultitouchSupport"),
            ]
        )
    ]
)
