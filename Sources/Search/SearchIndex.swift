import Foundation
import SQLite3

/// Índice de busca em SQLite FTS5, separado do SwiftData (como no Meetport): o SwiftData guarda os
/// itens, este arquivo só responde "quais ids batem com esta busca". Sem acento e sem maiúsculas.
public final class SearchIndex {
    public enum Failure: Error, CustomStringConvertible {
        case sqlite(String)
        public var description: String { if case .sqlite(let m) = self { return m }; return "" }
    }

    public struct Entry: Sendable {
        public var id: String
        public var text: String
        public var title: String
        public var app: String
        public var kind: String
        public init(id: String, text: String, title: String = "", app: String = "", kind: String = "") {
            self.id = id; self.text = text; self.title = title; self.app = app; self.kind = kind
        }
    }

    private var db: OpaquePointer?

    /// `path` nil = em memória (testes).
    public init(path: String? = nil) throws {
        let target = path ?? ":memory:"
        guard sqlite3_open_v2(target, &db, SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE | SQLITE_OPEN_NOMUTEX, nil) == SQLITE_OK else {
            throw Failure.sqlite("não abriu \(target)")
        }
        try exec("PRAGMA journal_mode=WAL; PRAGMA synchronous=NORMAL;")
        // O id do app (UUID) mora numa tabela comum com índice, ligada ao rowid do FTS: procurar um id
        // dentro da tabela FTS seria varrer tudo. Prefixos de 2 e 3 letras = busca "conforme digita" rápida.
        try exec("""
        CREATE TABLE IF NOT EXISTS docs(rowid INTEGER PRIMARY KEY, id TEXT NOT NULL UNIQUE);
        CREATE VIRTUAL TABLE IF NOT EXISTS clips USING fts5(
          text, title, app, kind,
          tokenize = 'unicode61 remove_diacritics 2',
          prefix = '2 3'
        );
        """)
    }

    deinit { sqlite3_close_v2(db) }

    public func upsert(_ e: Entry) throws {
        try delete(id: e.id)
        try run("INSERT INTO docs(id) VALUES (?)", [e.id])
        let rowid = String(sqlite3_last_insert_rowid(db))
        try run("INSERT INTO clips(rowid, text, title, app, kind) VALUES (?, ?, ?, ?, ?)",
                [rowid, e.text, e.title, e.app, e.kind])
    }

    public func upsert(_ entries: [Entry]) throws {
        try exec("BEGIN")
        do {
            for e in entries { try upsert(e) }
            try exec("COMMIT")
        } catch {
            try? exec("ROLLBACK")
            throw error
        }
    }

    public func delete(id: String) throws {
        var rowid: Int64?
        try query("SELECT rowid FROM docs WHERE id = ?", [id]) { rowid = sqlite3_column_int64($0, 0) }
        guard let rowid else { return }
        try run("DELETE FROM clips WHERE rowid = ?", [String(rowid)])
        try run("DELETE FROM docs WHERE rowid = ?", [String(rowid)])
    }

    public func count() throws -> Int {
        var n = 0
        try query("SELECT count(*) FROM docs", []) { n = Int(sqlite3_column_int64($0, 0)) }
        return n
    }

    /// Ids que batem com todas as palavras (cada uma como prefixo), mais relevantes primeiro.
    public func search(_ text: String, limit: Int = 200) throws -> [String] {
        guard let match = Self.matchExpression(text) else { return [] }
        var ids: [String] = []
        try query("""
            SELECT docs.id FROM clips JOIN docs ON docs.rowid = clips.rowid
            WHERE clips MATCH ? ORDER BY bm25(clips, 1.0, 2.0, 0.5, 0.2) LIMIT ?
            """,
                  [match, String(limit)]) { stmt in
            ids.append(String(cString: sqlite3_column_text(stmt, 0)))
        }
        return ids
    }

    /// "orçam 2027" → `"orçam"* "2027"*`. Aspas do usuário são escapadas; nada de sintaxe FTS crua.
    static func matchExpression(_ text: String) -> String? {
        let words = text.split(whereSeparator: { $0.isWhitespace }).map(String.init)
        guard !words.isEmpty else { return nil }
        return words.map { "\"" + $0.replacingOccurrences(of: "\"", with: "\"\"") + "\"*" }.joined(separator: " ")
    }

    // MARK: - SQLite

    private func exec(_ sql: String) throws {
        var err: UnsafeMutablePointer<CChar>?
        guard sqlite3_exec(db, sql, nil, nil, &err) == SQLITE_OK else {
            let msg = err.map { String(cString: $0) } ?? "erro"
            sqlite3_free(err)
            throw Failure.sqlite(msg)
        }
    }

    private func run(_ sql: String, _ args: [String]) throws {
        try query(sql, args) { _ in }
    }

    private static let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)

    private func query(_ sql: String, _ args: [String], row: (OpaquePointer) -> Void) throws {
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK, let stmt else {
            throw Failure.sqlite(String(cString: sqlite3_errmsg(db)))
        }
        defer { sqlite3_finalize(stmt) }
        for (i, a) in args.enumerated() {
            sqlite3_bind_text(stmt, Int32(i + 1), a, -1, Self.transient)
        }
        while true {
            let rc = sqlite3_step(stmt)
            if rc == SQLITE_ROW { row(stmt); continue }
            if rc == SQLITE_DONE { break }
            throw Failure.sqlite(String(cString: sqlite3_errmsg(db)))
        }
    }
}
