import Testing
@testable import Search

@Suite("Busca FTS5")
struct SearchTests {
    func index(_ entries: [SearchIndex.Entry]) throws -> SearchIndex {
        let i = try SearchIndex()
        try i.upsert(entries)
        return i
    }

    @Test func prefixoSemAcentoEMaiusculas() throws {
        let i = try index([
            .init(id: "1", text: "Orçamento 2027 do cliente", app: "Mail"),
            .init(id: "2", text: "Lista de compras", app: "Notas"),
        ])
        #expect(try i.search("orcam") == ["1"])
        #expect(try i.search("ORÇAMENTO 2027") == ["1"])
        #expect(try i.search("compr") == ["2"])
        #expect(try i.search("orçamento compras").isEmpty) // todas as palavras precisam bater
    }

    @Test func buscaPeloAppEPeloTitulo() throws {
        let i = try index([.init(id: "a", text: "x", title: "Relatório anual", app: "Safari")])
        #expect(try i.search("safari") == ["a"])
        #expect(try i.search("relat") == ["a"])
    }

    @Test func aspasDoUsuarioNaoQuebram() throws {
        let i = try index([.init(id: "q", text: #"ele disse "oi" e saiu"#)])
        #expect(try i.search(#""oi"#) == ["q"])
        #expect(try i.search("AND OR NOT *").isEmpty)
        #expect(try i.search("   ").isEmpty)
    }

    @Test func upsertSubstituiEDeleteRemove() throws {
        let i = try index([.init(id: "1", text: "antigo")])
        try i.upsert(.init(id: "1", text: "novo"))
        #expect(try i.count() == 1)
        #expect(try i.search("antigo").isEmpty)
        #expect(try i.search("novo") == ["1"])
        try i.delete(id: "1")
        #expect(try i.count() == 0)
    }
}
