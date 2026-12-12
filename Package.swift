// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Filch",
    platforms: [.macOS(.v14)],
    targets: [
        // Pure Swift ledger logic: no UI, no network. Shared with the iOS app later.
        .target(name: "FilchCore"),
        .executableTarget(name: "Filch", dependencies: ["FilchCore"],
                         // On-device model: macOS 26+. Weak, so the app still launches on macOS 14 and 15.
                         linkerSettings: [.unsafeFlags(["-Xlinker", "-weak_framework", "-Xlinker", "FoundationModels"])]),
        .testTarget(name: "FilchCoreTests", dependencies: ["FilchCore"]),
        .testTarget(name: "FilchTests", dependencies: ["Filch", "FilchCore"]),
    ],
    // ponytail: Swift 5 language mode; move to Swift 6 strict concurrency once the sync engine settles
    swiftLanguageModes: [.v5]
)
