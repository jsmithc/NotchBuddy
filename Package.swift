// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "NotchBuddy",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "NotchBuddy", targets: ["NotchBuddy"])
    ],
    targets: [
        .executableTarget(
            name: "NotchBuddy",
            path: "Sources/NotchBuddy",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("SwiftUI"),
                .linkedFramework("AVFoundation"),
                .linkedFramework("CoreAudio"),
                .linkedFramework("AudioToolbox"),
                .linkedFramework("ApplicationServices"),
                .linkedFramework("Carbon"),
                .linkedFramework("Vision"),
                .linkedFramework("CoreImage"),
                .linkedFramework("PDFKit"),
                .linkedFramework("Speech"),
                .linkedFramework("EventKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("IOKit")
            ]
        )
    ]
)
