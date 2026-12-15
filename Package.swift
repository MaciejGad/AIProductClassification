// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "AIProductClassification",
    platforms: [.macOS(.v13), .iOS(.v16)],
    products: [.library(name: "AIProductClassification", targets: ["AIProductClassification"])],
    targets: [
        .target(name: "AIProductClassification"),
        .testTarget(name: "AIProductClassificationTests", dependencies: ["AIProductClassification"],
                    resources: [.copy("Fixtures")])
    ],
    swiftLanguageModes: [.v6]
)
