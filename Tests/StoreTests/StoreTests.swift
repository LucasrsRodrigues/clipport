import ClipCore
import Foundation
import Testing
@testable import Store

@MainActor
private func capture(_ text: String, kind: ClipKind = .text, app: String = "Notas", at date: Date = Date(),
                     image: Data? = nil) -> PasteboardWatcher.Capture {
    let snap = PasteboardSnapshot(changeCount: 1, types: [], string: image == nil ? text : nil, imageData: image,
                                  sourceBundleID: "com.apple.Notes", sourceAppName: app)
    return PasteboardWatcher.Capture(snapshot: snap, kind: kind, hash: Classifier.contentHash(of: snap, kind: kind), date: date)
}

@Suite("Store") @MainActor
struct StoreTests {
    @Test func guardaEOrdenaPorUso() throws {
        let s = try ClipStore(directory: nil)
        let t = Date()
        try s.add(capture("primeiro", at: t))
        try s.add(capture("segundo", at: t.addingTimeInterval(1)))
        #expect(try s.recent().map(\.text) == ["segundo", "primeiro"])
        #expect(try s.count() == 2)
    }

    @Test func mesmoConteudoSobeEmVezDeDuplicar() throws {
        let s = try ClipStore(directory: nil)
        let t = Date()
        #expect(try s.add(capture("a", at: t)) == .inserted)
        try s.add(capture("b", at: t.addingTimeInterval(1)))
        #expect(try s.add(capture("a", app: "Safari", at: t.addingTimeInterval(2))) == .bumped)
        #expect(try s.count() == 2)
        let top = try #require(try s.recent(limit: 1).first)
        #expect(top.text == "a")
        #expect(top.sourceAppName == "Safari")
    }

    @Test func buscaPeloIndice() throws {
        let s = try ClipStore(directory: nil)
        try s.add(capture("Orçamento 2027 do cliente"))
        try s.add(capture("https://exemplo.com", kind: .link, app: "Safari"))
        #expect(try s.search("orcam").map(\.text) == ["Orçamento 2027 do cliente"])
        #expect(try s.search("safari").map(\.kindRaw) == ["link"])
    }

    @Test func imagemVaiParaBlobs() throws {
        let s = try ClipStore(directory: nil)
        let png = Data([0x89, 0x50, 0x4E, 0x47, 1, 2, 3])
        try s.add(capture("", kind: .image, image: png))
        let item = try #require(try s.recent().first)
        let url = try #require(s.blobURL(for: item))
        #expect(url.pathExtension == "png")
        #expect(try Data(contentsOf: url) == png)
        try s.delete(item)
        #expect(!FileManager.default.fileExists(atPath: url.path))
    }

    @Test func retencaoPoupaPinboard() throws {
        let s = try ClipStore(directory: nil)
        let now = Date()
        try s.add(capture("velho", at: now.addingTimeInterval(-40 * 86_400)))
        try s.add(capture("fixado", at: now.addingTimeInterval(-40 * 86_400)))
        try s.add(capture("novo", at: now))
        let board = Pinboard(name: "Trabalho", colorRaw: "blue", order: 0)
        s.context.insert(board)
        try #require(try s.search("fixado").first).pinboards = [board]
        #expect(try s.applyRetention(.month, now: now) == 1)
        #expect(Set(try s.recent(limit: 10).map(\.text)) == ["fixado", "novo"])
        #expect(try s.search("velho").isEmpty)
        #expect(try s.applyRetention(.forever, now: now) == 0)
    }

    @Test func persisteEmDisco() throws {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("clipport-store-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: dir) }
        do {
            let s = try ClipStore(directory: dir)
            try s.add(capture("guardado"))
        }
        let s2 = try ClipStore(directory: dir)
        #expect(try s2.recent().map(\.text) == ["guardado"])
        #expect(try s2.search("guard").count == 1)
    }

    @Test func pinboardsMuitosParaMuitos() throws {
        let s = try ClipStore(directory: nil)
        try s.add(capture("resposta padrão"))
        let item = try #require(try s.recent(limit: 1).first)
        let work = try s.createPinboard(name: " Trabalho ", colorRaw: try s.suggestedPinboardColor())
        #expect(work.name == "Trabalho" && work.colorRaw == "red")
        #expect(try s.suggestedPinboardColor() == "orange")
        let ideas = try s.createPinboard(name: "Ideias", colorRaw: "yellow")
        try s.pin(item, to: work)
        try s.pin(item, to: ideas)
        try s.pin(item, to: ideas)
        #expect(item.pinboards.count == 2)
        #expect(try s.items(in: work).map(\.text) == ["resposta padrão"])
        try s.movePinboard(ideas, to: 0)
        #expect(try s.pinboards().map(\.name) == ["Ideias", "Trabalho"])
        try s.unpin(item, from: work)
        #expect(try s.items(in: work).isEmpty)
        try s.deletePinboard(ideas)
        #expect(try s.recent(limit: 5).count == 1)
        #expect(try s.pinboards().map(\.order) == [0])
    }

    @Test func filtrosCombinados() throws {
        let s = try ClipStore(directory: nil)
        let now = Date()
        try s.add(capture("fatura de novembro", app: "Mail", at: now.addingTimeInterval(-86_400 * 2)))
        try s.add(capture("https://banco.exemplo.com/fatura", kind: .link, app: "Safari", at: now.addingTimeInterval(-86_400 * 12)))
        try s.add(capture("lista do mercado", app: "Notas", at: now))
        #expect(try s.items(matching: "fatura").count == 2)
        #expect(try s.items(matching: "fatura", filter: .init(kinds: ["link"])).map(\.kindRaw) == ["link"])
        #expect(try s.items(filter: .init(apps: ["Mail", "Notas"])).count == 2)
        #expect(try s.items(filter: .init(date: .week), now: now).count == 2)
        #expect(try s.items(filter: .init(date: .today), now: now).map(\.text) == ["lista do mercado"])
        #expect(try s.sourceApps().count == 3)
    }

    @Test func renomearEEditar() throws {
        let s = try ClipStore(directory: nil)
        try s.add(capture("Reunião às 15h"))
        let item = try #require(try s.recent(limit: 1).first)
        try s.rename(item, to: "Reunião de design")
        #expect(try s.search("design").first?.id == item.id)
        try s.rename(item, to: "  ")
        #expect(item.title == nil)
        let copy = try s.addEdited(from: item, text: "Reunião às 16h", title: "Remarcada")
        #expect(try s.recent(limit: 2).map(\.id) == [copy.id, item.id])
        #expect(copy.title == "Remarcada" && item.text == "Reunião às 15h")
    }

    @Test func apagarHistoricoPoupaFixados() throws {
        let s = try ClipStore(directory: nil)
        let now = Date()
        try s.add(capture("a", at: now.addingTimeInterval(-10 * 86_400)))
        try s.add(capture("b", at: now))
        let board = try s.createPinboard(name: "Trabalho", colorRaw: "blue")
        try s.pin(try #require(try s.search("a").first), to: board)
        #expect(try s.countExpiring(.week, now: now) == 0)
        #expect(try s.eraseHistory() == 1)
        #expect(try s.recent(limit: 5).map(\.text) == ["a"])
    }

    @Test func limiteDeTamanho() throws {
        let s = try ClipStore(directory: nil)
        s.maxItemBytes = 4
        #expect(try s.add(capture("grande demais")) == .tooLarge)
        s.maxItemBytes = nil
        #expect(try s.add(capture("grande demais")) == .inserted)
    }
}
