import ClipCore
import Foundation
import Search
import SwiftData

/// Filtros da busca (Figma 02 [2]): tipo, app, pinboard e data. Combinam-se com E.
public struct ClipFilter: Equatable, Sendable {
    public enum DateRange: String, CaseIterable, Sendable {
        case today, week, month

        public var title: String {
            switch self {
            case .today: "Hoje"
            case .week: "Últimos 7 dias"
            case .month: "Últimos 30 dias"
            }
        }

        public func start(now: Date, calendar: Calendar = .current) -> Date {
            switch self {
            case .today: calendar.startOfDay(for: now)
            case .week: now.addingTimeInterval(-7 * 86_400)
            case .month: now.addingTimeInterval(-30 * 86_400)
            }
        }
    }

    public var kinds: Set<String> = []
    public var apps: Set<String> = []
    public var pinboards: Set<UUID> = []
    public var date: DateRange?

    public init(kinds: Set<String> = [], apps: Set<String> = [], pinboards: Set<UUID> = [], date: DateRange? = nil) {
        self.kinds = kinds
        self.apps = apps
        self.pinboards = pinboards
        self.date = date
    }

    public var isEmpty: Bool { kinds.isEmpty && apps.isEmpty && pinboards.isEmpty && date == nil }

    func matches(_ item: ClipItem, now: Date) -> Bool {
        if !kinds.isEmpty, !kinds.contains(item.kindRaw) { return false }
        if !apps.isEmpty, !apps.contains(item.sourceAppName ?? "") { return false }
        if !pinboards.isEmpty, !item.pinboards.contains(where: { pinboards.contains($0.id) }) { return false }
        if let date, item.lastUsedAt < date.start(now: now) { return false }
        return true
    }
}

extension ClipStore {
    // MARK: - Consulta

    /// Itens da aba (histórico ou um pinboard), com busca e filtros. Mais recente primeiro.
    public func items(in pinboard: Pinboard? = nil, matching text: String = "", filter: ClipFilter = .init(),
                      limit: Int = 300, now: Date = Date()) throws -> [ClipItem] {
        let q = text.trimmingCharacters(in: .whitespacesAndNewlines)
        var base: [ClipItem]
        if !q.isEmpty {
            base = try search(q, limit: 1000)
        } else if let pinboard {
            base = pinboard.items
        } else if filter.isEmpty {
            return try recent(limit: limit)
        } else {
            base = try context.fetch(FetchDescriptor<ClipItem>(sortBy: [SortDescriptor(\.lastUsedAt, order: .reverse)]))
        }
        if let pinboard { base = base.filter { $0.pinboards.contains { $0.id == pinboard.id } } }
        base = base.filter { filter.matches($0, now: now) }
        base.sort { $0.lastUsedAt > $1.lastUsedAt }
        return Array(base.prefix(limit))
    }

    /// Apps de origem que aparecem no histórico, do mais usado ao menos.
    public func sourceApps(limit: Int = 8) throws -> [String] {
        var counts: [String: Int] = [:]
        for item in try context.fetch(FetchDescriptor<ClipItem>()) {
            if let app = item.sourceAppName, !app.isEmpty { counts[app, default: 0] += 1 }
        }
        return counts.sorted { $0.value == $1.value ? $0.key < $1.key : $0.value > $1.value }.prefix(limit).map(\.key)
    }

    // MARK: - Pinboards

    public func pinboards() throws -> [Pinboard] {
        try context.fetch(FetchDescriptor<Pinboard>(sortBy: [SortDescriptor(\.order)]))
    }

    /// A próxima cor ainda não usada (cor sugerida no popover).
    public func suggestedPinboardColor() throws -> String {
        let used = Set(try pinboards().map(\.colorRaw))
        return Pinboard.colors.first { !used.contains($0) } ?? Pinboard.colors[0]
    }

    @discardableResult
    public func createPinboard(name: String, colorRaw: String) throws -> Pinboard {
        let board = Pinboard(name: name.trimmingCharacters(in: .whitespacesAndNewlines), colorRaw: colorRaw,
                             order: (try pinboards().map(\.order).max() ?? -1) + 1)
        context.insert(board)
        try context.save()
        return board
    }

    public func updatePinboard(_ board: Pinboard, name: String, colorRaw: String) throws {
        board.name = name.trimmingCharacters(in: .whitespacesAndNewlines)
        board.colorRaw = colorRaw
        try context.save()
    }

    /// Excluir o pinboard não apaga os itens: eles continuam no histórico.
    public func deletePinboard(_ board: Pinboard) throws {
        context.delete(board)
        try context.save()
        try renumberPinboards()
    }

    /// Põe o pinboard na posição `index` (arrastar abas).
    public func movePinboard(_ board: Pinboard, to index: Int) throws {
        var boards = try pinboards().filter { $0.id != board.id }
        boards.insert(board, at: min(max(index, 0), boards.count))
        for (i, b) in boards.enumerated() { b.order = i }
        try context.save()
    }

    private func renumberPinboards() throws {
        for (i, b) in try pinboards().enumerated() { b.order = i }
        try context.save()
    }

    public func pin(_ item: ClipItem, to board: Pinboard) throws {
        guard !item.pinboards.contains(where: { $0.id == board.id }) else { return }
        item.pinboards.append(board)
        try context.save()
    }

    public func unpin(_ item: ClipItem, from board: Pinboard) throws {
        item.pinboards.removeAll { $0.id == board.id }
        try context.save()
    }

    // MARK: - Renomear e editar

    /// Título vazio volta ao automático.
    public func rename(_ item: ClipItem, to title: String) throws {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        item.title = t.isEmpty ? nil : t
        try context.save()
        try reindex(item)
    }

    /// Salvar a edição cria um item novo no topo; o original fica (Figma 05b).
    @discardableResult
    public func addEdited(from original: ClipItem, text: String, title: String?, now: Date = Date()) throws -> ClipItem {
        let snapshot = PasteboardSnapshot(changeCount: 0, types: ["public.utf8-plain-text"], string: text,
                                          sourceBundleID: original.sourceBundleID, sourceAppName: original.sourceAppName)
        let kind: ClipKind = Classifier.kind(of: snapshot) ?? .text
        let capture = PasteboardWatcher.Capture(snapshot: snapshot, kind: kind,
                                                hash: Classifier.contentHash(of: snapshot, kind: kind), date: now)
        try add(capture)
        let hash = capture.hash
        var d = FetchDescriptor<ClipItem>(predicate: #Predicate { $0.contentHash == hash })
        d.fetchLimit = 1
        let item = try context.fetch(d).first!
        if let title, !title.trimmingCharacters(in: .whitespaces).isEmpty { try rename(item, to: title) }
        return item
    }

    /// O item guardado com este hash (a captura que acabou de entrar).
    public func item(withHash hash: String) throws -> ClipItem? {
        var d = FetchDescriptor<ClipItem>(predicate: #Predicate { $0.contentHash == hash })
        d.fetchLimit = 1
        return try context.fetch(d).first
    }

    func reindex(_ item: ClipItem) throws {
        try search.upsert(.init(id: item.id.uuidString, text: item.text + " " + item.filePaths.joined(separator: " "),
                                title: item.title ?? "", app: item.sourceAppName ?? "", kind: item.kindRaw))
    }
}
