// swift-tools-version: 6.2
import PackageDescription

let package = Package(
    name: "KadrPersistence",
    // Matches kadr's floor. Nothing here is platform-specific — the format is
    // plain values — but a package that cannot resolve against kadr is useless.
    platforms: [.iOS(.v17), .macOS(.v14), .tvOS(.v17), .visionOS(.v1)],
    products: [
        .library(name: "KadrPersistence", targets: ["KadrPersistence"]),
    ],
    dependencies: [
        // Until kadr 1.6 is released: freeze frames need its API. Switch to from: "1.6.0" before releasing.
        .package(url: "https://github.com/SteliyanH/kadr.git", branch: "develop"),
    ],
    targets: [
        .target(
            name: "KadrPersistence",
            dependencies: [.product(name: "Kadr", package: "kadr")],
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        // The README's examples, compiled so they cannot drift from the API they
        // demonstrate. Tools/readme-snippets.sh generates ReadmeSnippets.swift
        // from README.md; CI fails when that copy is stale. Not a product.
        .target(
            name: "KadrPersistenceExamples",
            dependencies: ["KadrPersistence", .product(name: "Kadr", package: "kadr")],
            path: "Examples",
            swiftSettings: [.swiftLanguageMode(.v6)]
        ),
        .testTarget(
            name: "KadrPersistenceTests",
            dependencies: ["KadrPersistence"],
            // Committed documents, decoded on every run. A format change that
            // breaks an existing project fails here rather than in someone's
            // library.
            resources: [.copy("Fixtures")]
        ),
    ]
)
