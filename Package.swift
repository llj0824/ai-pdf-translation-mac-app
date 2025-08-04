// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "PDFTranslator",
    platforms: [.macOS(.v12)],
    dependencies: [],
    targets: [
        .executableTarget(
            name: "PDFTranslator",
            dependencies: [],
            path: "SimpleApp"
        )
    ]
)
