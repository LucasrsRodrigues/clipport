import AppKit
import DesignSystem
import Store
import SwiftUI

/// Estado da prateleira: aba, itens, busca, filtros, seleção, camadas por cima e avisos.
@MainActor @Observable
final class ShelfModel {
    /// O que aparece acima da prateleira (o painel cresce para caber).
    enum Overlay: Equatable {
        case filters
        case pinboardEditor(editing: UUID?)
        case quickLook
        case editor(UUID)
        case confirm(Confirm)
    }

    struct Confirm: Equatable {
        enum Action: Equatable { case deleteItem(UUID), deletePinboard(UUID) }
        let title: String
        let message: String
        let button: String
        let action: Action
    }

    struct Toast: Equatable {
        let text: String
        var undo = false
        var symbol: String? = nil
    }

    let services: AppServices
    var store: ClipStore { services.store }

    private(set) var items: [ClipItem] = []
    private(set) var pinboards: [Pinboard] = []
    private(set) var apps: [String] = []
    /// nil = Histórico.
    private(set) var tab: UUID?
    /// Direção da troca de aba (para o slide de 16 pt).
    private(set) var tabDirection: CGFloat = 1
    var selection: UUID?
    var presented = false
    private(set) var toast: Toast?
    var renaming: UUID?
    /// Aba que acende quando um cartão passa por cima dela.
    var dropTarget: UUID?

    var overlay: Overlay? {
        didSet { if overlay != oldValue { onOverlayChange?(overlay != nil) } }
    }

    var query = "" {
        didSet { if query != oldValue { reload(); selection = items.first?.id } }
    }

    var filter = ClipFilter() {
        didSet { if filter != oldValue { reload(); selection = items.first?.id } }
    }

    @ObservationIgnored var onPaste: ((ClipItem, Bool) -> Void)?
    /// Pilha (Onda 4): abrir pelo botão e adicionar pelo menu do cartão / ⇧⌘C.
    @ObservationIgnored var onOpenStack: (() -> Void)?
    @ObservationIgnored var onOpenSettings: (() -> Void)?
    @ObservationIgnored var onAddToStack: ((ClipItem) -> Void)?
    @ObservationIgnored var onOverlayChange: ((Bool) -> Void)?
    @ObservationIgnored var focusSearch: (() -> Void)?
    @ObservationIgnored private var toastTask: Task<Void, Never>?
    @ObservationIgnored private var pendingDelete: (id: UUID, task: Task<Void, Never>)?

    init(services: AppServices) {
        self.services = services
    }

    // MARK: - Lista

    var currentPinboard: Pinboard? { pinboards.first { $0.id == tab } }
    var isSearching: Bool { !query.trimmingCharacters(in: .whitespaces).isEmpty || !filter.isEmpty }

    func reload(animated: Bool = false) {
        pinboards = (try? store.pinboards()) ?? []
        if tab != nil, currentPinboard == nil { tab = nil }
        var fresh = (try? store.items(in: currentPinboard, matching: query, filter: filter)) ?? []
        if let hidden = pendingDelete?.id { fresh.removeAll { $0.id == hidden } }
        if animated {
            withAnimation(Motion.cardInsert) { items = fresh }
        } else {
            items = fresh
        }
        if let selection, !items.contains(where: { $0.id == selection }) { self.selection = items.first?.id }
        if selection == nil { selection = items.first?.id }
    }

    func refreshApps() { apps = (try? store.sourceApps()) ?? [] }

    var selectedIndex: Int? { items.firstIndex { $0.id == selection } }
    var selectedItem: ClipItem? { selectedIndex.map { items[$0] } }
    func item(_ id: UUID) -> ClipItem? { items.first { $0.id == id } }

    func move(_ delta: Int) {
        guard !items.isEmpty else { return }
        let i = min(max((selectedIndex ?? 0) + delta, 0), items.count - 1)
        withAnimation(Motion.select) { selection = items[i].id }
    }

    func selectEdge(last: Bool) {
        withAnimation(Motion.select) { selection = (last ? items.last : items.first)?.id }
    }

    // MARK: - Abas (Figma 03 [1])

    func selectTab(_ id: UUID?) {
        guard id != tab else { return }
        let order = [nil] + pinboards.map { Optional($0.id) }
        let from = order.firstIndex(of: tab) ?? 0
        let to = order.firstIndex(of: id) ?? 0
        tabDirection = to >= from ? 1 : -1
        withAnimation(Motion.tabSwitch) {
            tab = id
            renaming = nil
            reload()
            selection = items.first?.id
        }
    }

    func switchTab(_ delta: Int) {
        let order = [nil] + pinboards.map { Optional($0.id) }
        let i = (order.firstIndex(of: tab) ?? 0) + delta
        guard order.indices.contains(i) else { return }
        selectTab(order[i])
    }

    func savePinboard(editing: UUID?, name: String, color: String) {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        if let editing, let board = pinboards.first(where: { $0.id == editing }) {
            try? store.updatePinboard(board, name: trimmed, colorRaw: color)
            overlay = nil
            reload()
        } else if let board = try? store.createPinboard(name: trimmed, colorRaw: color) {
            overlay = nil
            reload()
            selectTab(board.id)
        }
        focusSearch?()
    }

    func askDeletePinboard(_ board: Pinboard) {
        overlay = .confirm(.init(title: "Excluir “\(board.name)”?",
                                 message: "Os itens continuam no histórico; só o pinboard sai.",
                                 button: "Excluir pinboard", action: .deletePinboard(board.id)))
    }

    func movePinboard(_ id: UUID, before target: UUID) {
        guard id != target, let board = pinboards.first(where: { $0.id == id }),
              let index = pinboards.firstIndex(where: { $0.id == target }) else { return }
        withAnimation(Motion.tabSwitch) {
            try? store.movePinboard(board, to: index)
            reload()
        }
    }

    // MARK: - Ações nos itens (Figma 03 [3])

    func pasteSelected(plain: Bool) {
        guard let item = selectedItem else { return }
        onPaste?(item, plain)
    }

    /// ⌘1–⌘9: só os 9 primeiros.
    func paste(index: Int, plain: Bool) {
        guard items.indices.contains(index) else { return }
        selection = items[index].id
        onPaste?(items[index], plain)
    }

    func addToStack(_ item: ClipItem) {
        onAddToStack?(item)
        showToast("Na Pilha: \(StackModel.label(item))")
    }

    func copy(_ item: ClipItem) {
        services.copy(item)
        showToast("Copiado")
    }

    func copyRGB(_ item: ClipItem) {
        guard let c = ColorValue(item.text) else { return }
        services.copyText("rgb(\(c.r), \(c.g), \(c.b))")
        showToast("Copiado como rgb()")
    }

    func open(_ item: ClipItem) {
        switch item.kindRaw {
        case "link":
            if let url = URL(string: item.text.trimmingCharacters(in: .whitespacesAndNewlines)) { NSWorkspace.shared.open(url) }
        case "file":
            for path in item.filePaths { NSWorkspace.shared.open(URL(fileURLWithPath: path)) }
        case "image":
            guard let url = store.blobURL(for: item) else { return }
            let preview = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.Preview")
            if let preview {
                NSWorkspace.shared.open([url], withApplicationAt: preview, configuration: NSWorkspace.OpenConfiguration())
            } else {
                NSWorkspace.shared.open(url)
            }
        default: break
        }
    }

    static func canOpen(_ item: ClipItem) -> Bool { ["link", "file", "image"].contains(item.kindRaw) }
    static func canEdit(_ item: ClipItem) -> Bool { ["text", "link", "code"].contains(item.kindRaw) }

    func togglePin(_ item: ClipItem, _ board: Pinboard) {
        if item.pinboards.contains(where: { $0.id == board.id }) {
            try? store.unpin(item, from: board)
        } else {
            try? store.pin(item, to: board)
            showToast("Fixado em \(board.name)")
        }
        reload()
    }

    func pin(itemID: UUID, to boardID: UUID) {
        guard let item = item(itemID) ?? ((try? store.items(limit: 2000)) ?? []).first(where: { $0.id == itemID }),
              let board = pinboards.first(where: { $0.id == boardID }) else { return }
        try? store.pin(item, to: board)
        showToast("Fixado em \(board.name)")
        reload()
    }

    func unpinFromCurrent(_ item: ClipItem) {
        guard let board = currentPinboard else { return }
        try? store.unpin(item, from: board)
        withAnimation(Motion.cardInsert) { reload() }
    }

    func startRename(_ item: ClipItem) {
        selection = item.id
        renaming = item.id
    }

    func commitRename(_ item: ClipItem, title: String) {
        try? store.rename(item, to: title)
        renaming = nil
        focusSearch?()
    }

    func cancelRename() {
        renaming = nil
        focusSearch?()
    }

    func startEdit(_ item: ClipItem) {
        guard Self.canEdit(item) else { return }
        selection = item.id
        overlay = .editor(item.id)
    }

    func saveEdit(_ item: ClipItem, text: String, title: String) {
        guard let copy = try? store.addEdited(from: item, text: text, title: title) else { return }
        overlay = nil
        if tab != nil { selectTab(nil) }
        reload(animated: true)
        selection = copy.id
        focusSearch?()
    }

    /// Fixado: confirma. No histórico: some na hora e ⌘Z desfaz por 10 s.
    func requestDelete(_ item: ClipItem) {
        if item.isPinned {
            let names = item.pinboards.map(\.name).joined(separator: ", ")
            overlay = .confirm(.init(title: "Excluir item fixado?",
                                     message: "Ele está em \(names). Excluir apaga do histórico e dos pinboards.",
                                     button: "Excluir", action: .deleteItem(item.id)))
            return
        }
        finishPendingDelete()
        let next = nextSelection(after: item.id)
        let task = Task { [weak self] in
            try? await Task.sleep(for: .seconds(10))
            guard !Task.isCancelled else { return }
            self?.finishPendingDelete()
        }
        pendingDelete = (item.id, task)
        withAnimation(Motion.cardInsert) { items.removeAll { $0.id == item.id } }
        selection = next
        showToast("Item excluído · ⌘Z desfaz", undo: true, hold: .seconds(10))
    }

    func undoDelete() -> Bool {
        guard let pending = pendingDelete else { return false }
        pending.task.cancel()
        pendingDelete = nil
        withAnimation(Motion.cardInsert) { reload() }
        selection = pending.id
        withAnimation(Motion.toastOut) { toast = nil }
        return true
    }

    func confirm(_ c: Confirm) {
        switch c.action {
        case .deleteItem(let id):
            if let item = item(id) {
                let next = nextSelection(after: id)
                try? store.delete(item)
                services.refreshCount()
                selection = next
            }
        case .deletePinboard(let id):
            if let board = pinboards.first(where: { $0.id == id }) {
                try? store.deletePinboard(board)
                if tab == id { tab = nil }
            }
        }
        overlay = nil
        withAnimation(Motion.cardInsert) { reload() }
        focusSearch?()
    }

    private func finishPendingDelete() {
        guard let pending = pendingDelete else { return }
        pending.task.cancel()
        pendingDelete = nil
        let all = (try? store.items(limit: 5000)) ?? []
        if let item = all.first(where: { $0.id == pending.id }) {
            try? store.delete(item)
            services.refreshCount()
        }
    }

    private func nextSelection(after id: UUID) -> UUID? {
        guard let i = items.firstIndex(where: { $0.id == id }) else { return selection }
        if items.indices.contains(i + 1) { return items[i + 1].id }
        return i > 0 ? items[i - 1].id : nil
    }

    // MARK: - Filtros como fichas (Figma 02 [2])

    struct Token: Identifiable, Equatable {
        enum Kind: Equatable { case kind(String), app(String), pinboard(UUID), date }
        let kind: Kind
        let label: String
        let symbol: String
        var id: String { "\(kind)" }
    }

    var tokens: [Token] {
        var t: [Token] = []
        for k in filter.kinds.sorted() { t.append(.init(kind: .kind(k), label: "Tipo: \(KindStyle.of(k).label)", symbol: KindStyle.of(k).symbol)) }
        for a in filter.apps.sorted() { t.append(.init(kind: .app(a), label: "App: \(a)", symbol: "app")) }
        for p in pinboards where filter.pinboards.contains(p.id) { t.append(.init(kind: .pinboard(p.id), label: "Pin: \(p.name)", symbol: "pin")) }
        if let d = filter.date { t.append(.init(kind: .date, label: "Data: \(d.title.lowercased())", symbol: "clock")) }
        return t
    }

    func remove(_ token: Token) {
        switch token.kind {
        case .kind(let k): filter.kinds.remove(k)
        case .app(let a): filter.apps.remove(a)
        case .pinboard(let id): filter.pinboards.remove(id)
        case .date: filter.date = nil
        }
    }

    func removeLastToken() -> Bool {
        guard let last = tokens.last else { return false }
        remove(last)
        return true
    }

    /// "tipo:li" → sugere "Link"; Tab completa (Figma 02 [2]).
    var completion: (label: String, apply: () -> Void)? {
        guard let word = query.split(separator: " ", omittingEmptySubsequences: false).last,
              let colon = word.firstIndex(of: ":") else { return nil }
        let key = word[..<colon].lowercased()
        let value = word[word.index(after: colon)...].lowercased().folding(options: .diacriticInsensitive, locale: nil)
        func matches(_ s: String) -> Bool {
            s.lowercased().folding(options: .diacriticInsensitive, locale: nil).hasPrefix(value)
        }
        let rest = String(query.dropLast(word.count)).trimmingCharacters(in: .whitespaces)
        switch key {
        case "tipo":
            guard let k = ["text", "link", "image", "color", "file", "code"].first(where: { matches(KindStyle.of($0).label) }) else { return nil }
            return ("Tipo: \(KindStyle.of(k).label)", { [self] in filter.kinds.insert(k); query = rest })
        case "app":
            guard let a = apps.first(where: matches) else { return nil }
            return ("App: \(a)", { [self] in filter.apps.insert(a); query = rest })
        case "pin":
            guard let p = pinboards.first(where: { matches($0.name) }) else { return nil }
            return ("Pin: \(p.name)", { [self] in filter.pinboards.insert(p.id); query = rest })
        case "data":
            guard let d = ClipFilter.DateRange.allCases.first(where: { matches($0.title) }) else { return nil }
            return ("Data: \(d.title.lowercased())", { [self] in filter.date = d; query = rest })
        default:
            return nil
        }
    }

    func clearSearch() {
        query = ""
        filter = ClipFilter()
    }

    // MARK: - Aviso

    func showToast(_ text: String, undo: Bool = false, symbol: String? = nil, hold: Duration = Motion.toastHold) {
        toastTask?.cancel()
        withAnimation(Motion.toastIn) { toast = Toast(text: text, undo: undo, symbol: symbol) }
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: hold)
            guard !Task.isCancelled else { return }
            withAnimation(Motion.toastOut) { self?.toast = nil }
        }
    }

    func clearToast() {
        toastTask?.cancel()
        toast = nil
    }
}
