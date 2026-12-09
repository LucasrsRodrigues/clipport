// swift-tools-version: 6.0
import PackageDescription

// Provas da Onda 0 (descartáveis). O código que vale está no pacote da raiz.
let package = Package(
    name: "clipport-phase0",
    platforms: [.macOS(.v15)],
    dependencies: [.package(name: "clipport", path: "..")],
    targets: [
        .executableTarget(name: "clip", dependencies: [
            .product(name: "ClipCore", package: "clipport"),
            .product(name: "Search", package: "clipport"),
        ]),
    ]
)
