// swift-tools-version: 6.0
// SPDX-FileCopyrightText: 2026 The TotalDrop Contributors
// SPDX-License-Identifier: GPL-3.0-or-later

import PackageDescription

let package = Package(
    name: "TotalDropIPadOS",
    defaultLocalization: "en",
    platforms: [
        .iOS(.v18),
    ],
    products: [
        .library(
            name: "TotalDropIPadOS",
            targets: ["TotalDropIPadOS"]
        ),
    ],
    targets: [
        .target(
            name: "TotalDropIPadOS",
            path: "Sources/TotalDropIPadOS",
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ],
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("UIKit"),
                .linkedFramework("BackgroundTasks"),
                .linkedFramework("CoreImage"),
                .linkedFramework("UniformTypeIdentifiers"),
            ]
        ),
        .testTarget(
            name: "TotalDropIPadOSTests",
            dependencies: ["TotalDropIPadOS"],
            path: "Tests/TotalDropIPadOSTests",
            swiftSettings: [
                .swiftLanguageMode(.v6),
            ]
        ),
    ]
)
