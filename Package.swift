// swift-tools-version: 6.0
import PackageDescription

// Camadas (dependência só para baixo), conforme o Figma, página 08:
//   App/ (projeto Xcode, @main) → AppUI → Store (SwiftData) + Search (FTS5) + Paste → ClipCore
//   AppUI → DesignSystem (tokens e marca do Figma)
// Phase0/ é um pacote à parte com as provas da Onda 0 (não entra no app).
let package = Package(
    name: "clipport",
    platforms: [.macOS(.v15)],
    products: [
        .library(name: "ClipCore", targets: ["ClipCore"]),
        .library(name: "Search", targets: ["Search"]),
        .library(name: "Paste", targets: ["Paste"]),
        .library(name: "Store", targets: ["Store"]),
        .library(name: "DesignSystem", targets: ["DesignSystem"]),
        .library(name: "AppUI", targets: ["AppUI"]),
    ],
    targets: [
        // Watcher do NSPasteboard, tipo do item, hash e filtros de privacidade.
        .target(name: "ClipCore"),
        // Índice SQLite FTS5 separado (como o Meetport).
        .target(name: "Search", linkerSettings: [.linkedLibrary("sqlite3")]),
        // Colar no app ativo (⌘V via CGEvent) e escrever no pasteboard marcando a origem.
        .target(name: "Paste", dependencies: ["ClipCore"]),
        // SwiftData (itens, pinboards) + arquivos grandes em blobs/ + retenção; mantém o índice de busca.
        .target(name: "Store", dependencies: ["ClipCore", "Search"]),
        // Tokens, marca e estilos dos tipos, gerados a partir do Figma.
        .target(name: "DesignSystem"),
        // Serviços do app e interface (barra de menu; prateleira na Onda 2).
        .target(name: "AppUI", dependencies: ["ClipCore", "Search", "Paste", "Store", "DesignSystem"]),
        // Ferramenta: gera ícone, banner e fundo do .dmg a partir das views da marca.
        .executableTarget(name: "Brand", dependencies: ["DesignSystem"]),
        .testTarget(name: "ClipCoreTests", dependencies: ["ClipCore"]),
        .testTarget(name: "SearchTests", dependencies: ["Search"]),
        .testTarget(name: "StoreTests", dependencies: ["Store", "ClipCore"]),
    ]
)
