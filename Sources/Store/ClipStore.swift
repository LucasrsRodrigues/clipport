import ClipCore
import Foundation
import Search
import SwiftData

/// Guarda o histórico: SwiftData para os itens, arquivos em `blobs/` para imagens e o índice FTS5
/// para a busca. Pasta padrão: ~/Library/Application Support/Clipport.
@MainActor
public final class ClipStore {
    /// Limite por item (sugestão do Figma, ainda em aberto na página 01). Acima disso o item não entra.
    public static let defaultMaxItemBytes = 50 * 1024 * 1024
    /// Itens maiores não entram (Ajustes → Geral). nil = sem limite.
    public var maxItemBytes: Int? = ClipStore.defaultMaxItemBytes

    public let container: ModelContainer
    public var context: ModelContext { container.mainContext }
    public let search: SearchIndex
    public let blobsDir: URL
    /// Pasta dos dados (nil em memória).
    public let directory: URL?

    public static var defaultDirectory: URL {
        FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
            .appendingPathComponent("Clipport", isDirectory: true)
    }

    /// `directory` nil = tudo em memória e numa pasta temporária (testes).
    public init(directory: URL? = ClipStore.defaultDirectory) throws {
        let fm = FileManager.default
        let schema = Schema([ClipItem.self, Pinboard.self])
        self.directory = directory
        if let directory {
            try fm.createDirectory(at: directory, withIntermediateDirectories: true)
            blobsDir = directory.appendingPathComponent("blobs", isDirectory: true)
            container = try ModelContainer(for: schema, configurations: ModelConfiguration(
                schema: schema, url: directory.appendingPathComponent("Clipport.store")))
            search = try SearchIndex(path: directory.appendingPathComponent("Search.sqlite").path)
        } else {
            blobsDir = fm.temporaryDirectory.appendingPathComponent("clipport-blobs-\(UUID().uuidString)", isDirectory: true)
            container = try ModelContainer(for: schema, configurations: ModelConfiguration(schema: schema, isStoredInMemoryOnly: true))
            search = try SearchIndex()
        }
        try fm.createDirectory(at: blobsDir, withIntermediateDirectories: true)
    }

    public enum AddResult: Equatable {
        case inserted
        /// Mesmo conteúdo já existia: o item antigo sobe para o topo.
        case bumped
        case tooLarge
    }

    /// Guarda uma captura do watcher.
    @discardableResult
    public func add(_ c: PasteboardWatcher.Capture) throws -> AddResult {
        let size = c.snapshot.imageData?.count ?? c.snapshot.string?.utf8.count ?? 0
        if let max = maxItemBytes, size > max { return .tooLarge }

        let hash = c.hash
        var existing = FetchDescriptor<ClipItem>(predicate: #Predicate { $0.contentHash == hash })
        existing.fetchLimit = 1
        if let old = try context.fetch(existing).first {
            old.lastUsedAt = c.date
            old.sourceBundleID = c.snapshot.sourceBundleID ?? old.sourceBundleID
            old.sourceAppName = c.snapshot.sourceAppName ?? old.sourceAppName
            try context.save()
            return .bumped
        }

        let id = UUID()
        var blobName: String?
        var text = c.snapshot.string ?? ""
        let files = c.snapshot.fileURLs.map(\.path)
        switch c.kind {
        case .image:
            guard let data = c.snapshot.imageData else { break }
            let ext = data.starts(with: [0x89, 0x50, 0x4E, 0x47]) ? "png" : "tiff"
            blobName = "\(id.uuidString).\(ext)"
            try data.write(to: blobsDir.appendingPathComponent(blobName!), options: .atomic)
            if text.isEmpty { text = "Imagem" }
        case .file:
            text = files.map { ($0 as NSString).lastPathComponent }.joined(separator: ", ")
        default: break
        }

        let item = ClipItem(id: id, kindRaw: c.kind.rawValue, text: text,
                            sourceBundleID: c.snapshot.sourceBundleID, sourceAppName: c.snapshot.sourceAppName,
                            date: c.date, contentHash: hash, blobName: blobName, filePaths: files, byteSize: size)
        context.insert(item)
        try context.save()
        try search.upsert(.init(id: id.uuidString, text: text + " " + files.joined(separator: " "),
                                app: c.snapshot.sourceAppName ?? "", kind: c.kind.rawValue))
        return .inserted
    }

    /// Mais recentes primeiro.
    public func recent(limit: Int = 5) throws -> [ClipItem] {
        var d = FetchDescriptor<ClipItem>(sortBy: [SortDescriptor(\.lastUsedAt, order: .reverse)])
        d.fetchLimit = limit
        return try context.fetch(d)
    }

    public func count() throws -> Int {
        try context.fetchCount(FetchDescriptor<ClipItem>())
    }

    /// Itens que batem com a busca, na ordem de relevância do índice.
    public func search(_ text: String, limit: Int = 200) throws -> [ClipItem] {
        let ids = try search.search(text, limit: limit).compactMap(UUID.init(uuidString:))
        guard !ids.isEmpty else { return [] }
        let found = try context.fetch(FetchDescriptor<ClipItem>(predicate: #Predicate { ids.contains($0.id) }))
        let byID = Dictionary(uniqueKeysWithValues: found.map { ($0.id, $0) })
        return ids.compactMap { byID[$0] }
    }

    public func blobURL(for item: ClipItem) -> URL? {
        item.blobName.map { blobsDir.appendingPathComponent($0) }
    }

    /// Marca como usado agora (colar sobe o item para o topo).
    public func touch(_ item: ClipItem, at date: Date = Date()) throws {
        item.lastUsedAt = date
        try context.save()
    }

    public func delete(_ item: ClipItem) throws {
        if let url = blobURL(for: item) { try? FileManager.default.removeItem(at: url) }
        try search.delete(id: item.id.uuidString)
        context.delete(item)
        try context.save()
    }

    /// "Apagar histórico…": tudo, menos itens fixados em pinboards. Devolve quantos saíram.
    @discardableResult
    public func eraseHistory() throws -> Int {
        let all = try context.fetch(FetchDescriptor<ClipItem>()).filter { !$0.isPinned }
        for item in all {
            if let url = blobURL(for: item) { try? FileManager.default.removeItem(at: url) }
            try search.delete(id: item.id.uuidString)
            context.delete(item)
        }
        try context.save()
        return all.count
    }

    /// Quantos itens sairiam com este prazo (alerta ao diminuir o prazo).
    public func countExpiring(_ policy: Retention, now: Date = Date()) throws -> Int {
        guard let interval = policy.interval else { return 0 }
        let cutoff = now.addingTimeInterval(-interval)
        return try context.fetch(FetchDescriptor<ClipItem>(predicate: #Predicate { $0.lastUsedAt < cutoff }))
            .filter { !$0.isPinned }.count
    }

    /// Espaço usado no disco (banco + índice + imagens).
    public func diskUsage() -> Int64 {
        guard let dir = directory,
              let e = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: [.fileSizeKey]) else { return 0 }
        var total: Int64 = 0
        for case let url as URL in e {
            total += Int64((try? url.resourceValues(forKeys: [.fileSizeKey]).fileSize) ?? 0)
        }
        return total
    }

    /// Apaga o que passou do prazo. Itens em pinboard nunca expiram. Devolve quantos saíram.
    @discardableResult
    public func applyRetention(_ policy: Retention, now: Date = Date()) throws -> Int {
        guard let interval = policy.interval else { return 0 }
        let cutoff = now.addingTimeInterval(-interval)
        let old = try context.fetch(FetchDescriptor<ClipItem>(predicate: #Predicate {
            $0.lastUsedAt < cutoff
        })).filter { !$0.isPinned }
        for item in old {
            if let url = blobURL(for: item) { try? FileManager.default.removeItem(at: url) }
            try search.delete(id: item.id.uuidString)
            context.delete(item)
        }
        try context.save()
        return old.count
    }
}
