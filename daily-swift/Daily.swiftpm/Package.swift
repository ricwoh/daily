// swift-tools-version: 5.9

// WICHTIG: Diese Package.swift ist für Swift Playgrounds (App-Projekt).
// `AppleProductTypes` und `.iOSApplication` gibt es NUR in Swift Playgrounds /
// Xcode – nicht im normalen SwiftPM auf dem Mac/Linux-Terminal.

import PackageDescription
import AppleProductTypes

let package = Package(
    name: "Daily",
    platforms: [
        .iOS("18.0")
    ],
    products: [
        .iOSApplication(
            name: "Daily",
            targets: ["AppModule"],
            displayVersion: "1.0",
            bundleVersion: "1",
            appIcon: .placeholder(icon: .sun),
            accentColor: .presetColor(.orange),
            supportedDeviceFamilies: [
                .pad,
                .phone
            ],
            supportedInterfaceOrientations: [
                .portrait,
                .landscapeRight,
                .landscapeLeft,
                .portraitUpsideDown(.when(deviceFamilies: [.pad]))
            ]
        )
    ],
    targets: [
        .executableTarget(
            name: "AppModule",
            path: "Sources"
        )
    ]
)
