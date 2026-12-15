// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AIProductClassification",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [
        .library(name: "AIProductClassification", targets: ["AIProductClassification"]),
        .executable(name: "YarnColorCLI", targets: ["YarnColorCLI"])
    ],
    targets: [
        .target(name: "AIProductClassification"),
        .executableTarget(name: "YarnColorCLI", dependencies: ["AIProductClassification"]),
        .testTarget(name: "AIProductClassificationTests", dependencies: ["AIProductClassification", "YarnColorCLI"],
                    resources: [.copy("Fixtures")])
    ],
    swiftLanguageModes: [.v6]
)
