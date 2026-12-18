// swift-tools-version: 6.2
import PackageDescription

// Layers, from the inside out:
//   JustClipDomain        – value types, repository contracts, markdown parsing. No SwiftData, no UI.
//   JustClipData          – SwiftData + CloudKit implementation of the Domain repositories.
//   JustClipPresentation  – @Observable ViewModels. Depends on Domain only; the app injects Data.
let package = Package(
    name: "JustClipKit",
    defaultLocalization: "en",
    platforms: [.iOS(.v26), .macOS(.v26)],
    products: [
        .library(
            name: "JustClipKit",
            targets: ["JustClipDomain", "JustClipData", "JustClipPresentation"]
        ),
    ],
    targets: [
        .target(name: "JustClipDomain", resources: [.process("Localizable.xcstrings")]),
        .target(
            name: "JustClipData",
            dependencies: ["JustClipDomain"]
        ),
        .target(
            name: "JustClipPresentation",
            dependencies: ["JustClipDomain"],
            resources: [.process("Localizable.xcstrings")],
            swiftSettings: [.defaultIsolation(MainActor.self)]
        ),
        .testTarget(name: "JustClipDomainTests", dependencies: ["JustClipDomain"]),
        .testTarget(name: "JustClipDataTests", dependencies: ["JustClipData"]),
        .testTarget(name: "JustClipPresentationTests", dependencies: ["JustClipPresentation"]),
    ]
)
