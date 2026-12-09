import AppKit
import ClipCore
import Store

/// Histórico de exemplo igual ao da tela 01 do Figma (para conferir o visual e gravar o README).
@MainActor
enum DemoData {
    static func seed(_ store: ClipStore, now: Date = Date()) throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("ClipportDemo", isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let pdf = dir.appendingPathComponent("proposta-cliente.pdf")
        let svg = dir.appendingPathComponent("logo-final.svg")
        try Data(count: 3_400_000).write(to: pdf)
        try Data(count: 800_000).write(to: svg)

        // Do mais antigo ao mais novo, para o mais novo ficar à esquerda.
        let entries: [(PasteboardSnapshot, minutesAgo: Double)] = [
            (snap(files: [pdf, svg], app: ("com.apple.finder", "Finder")), 180),
            (snap("swift build -c release\n./scripts/release.sh", app: ("com.apple.Terminal", "Terminal")), 120),
            (snap(image: gradientPNG(), app: ("com.apple.screencaptureui", "Captura de Tela")), 60),
            (snap("#FF6B35", app: ("com.figma.Desktop", "Figma")), 25),
            (snap("https://exemplo.com.br/artigos/produtividade-no-mac", app: ("com.apple.Safari", "Safari")), 4),
            (snap("Reunião às 15h com o time de design: revisar o protótipo do painel e as novas cores dos cartões.",
                  app: ("com.apple.Notes", "Notas")), 0.2),
        ]
        for (s, ago) in entries {
            guard let kind = Classifier.kind(of: s) else { continue }
            let capture = PasteboardWatcher.Capture(snapshot: s, kind: kind,
                                                    hash: Classifier.contentHash(of: s, kind: kind),
                                                    date: now.addingTimeInterval(-ago * 60))
            try store.add(capture)
        }
        // Pinboards da tela 03.
        let boards = try [("Trabalho", "blue"), ("Ideias", "yellow"), ("Links úteis", "green"), ("Snippets", "purple")]
            .map { try store.createPinboard(name: $0.0, colorRaw: $0.1) }
        let recent = try store.recent(limit: 10)
        func item(_ kind: String) -> ClipItem? { recent.first { $0.kindRaw == kind } }
        if let t = item("text") { try store.pin(t, to: boards[0]) }
        if let l = item("link") { try store.pin(l, to: boards[2]) }
        if let c = item("code") { try store.pin(c, to: boards[0]); try store.pin(c, to: boards[1]) }
        if let k = item("color") { try store.pin(k, to: boards[0]) }
    }

    private static func snap(_ text: String? = nil, files: [URL] = [], image: Data? = nil,
                             app: (String, String)) -> PasteboardSnapshot {
        var types: [String] = []
        if text != nil { types.append("public.utf8-plain-text") }
        if !files.isEmpty { types.append("public.file-url") }
        if image != nil { types.append("public.png") }
        return PasteboardSnapshot(changeCount: 0, types: types, string: text, fileURLs: files, imageData: image,
                                  sourceBundleID: app.0, sourceAppName: app.1)
    }

    /// 1280 × 800, azul → roxo → pêssego, como a imagem de exemplo do Figma.
    private static func gradientPNG() -> Data? {
        guard let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1280, pixelsHigh: 800, bitsPerSample: 8,
                                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0) else { return nil }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
        NSGradient(colors: [NSColor(srgbRed: 0.25, green: 0.36, blue: 0.86, alpha: 1),
                            NSColor(srgbRed: 0.75, green: 0.36, blue: 0.85, alpha: 1),
                            NSColor(srgbRed: 0.98, green: 0.75, blue: 0.55, alpha: 1)])?
            .draw(in: NSRect(x: 0, y: 0, width: 1280, height: 800), angle: -40)
        NSGraphicsContext.restoreGraphicsState()
        return rep.representation(using: .png, properties: [:])
    }
}
