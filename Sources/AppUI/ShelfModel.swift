import AppKit
import DesignSystem
import Store
import SwiftUI

/// Estado da prateleira: itens visíveis, busca, seleção e o aviso (toast).
@MainActor @Observable
final class ShelfModel {
    let services: AppServices
    var store: ClipStore { services.store }

    private(set) var items: [ClipItem] = []
    var selection: UUID?
    /// Controla a animação de entrada/saída (Figma 01 [1]).
    var presented = false
    var toast: String?
    var query = "" {
        didSet { if query != oldValue { reload(); selection = items.first?.id } }
    }

    /// O painel decide o que fazer depois de colar (fechar e mandar ⌘V).
    @ObservationIgnored var onPaste: ((ClipItem, Bool) -> Void)?
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    init(services: AppServices) {
        self.services = services
    }

    func reload(animated: Bool = false) {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        let fresh = (q.isEmpty ? try? store.recent(limit: 300) : try? store.search(q, limit: 200)) ?? []
        if animated {
            withAnimation(Motion.cardInsert) { items = fresh }
        } else {
            items = fresh
        }
        if let selection, !items.contains(where: { $0.id == selection }) { self.selection = items.first?.id }
        if selection == nil { selection = items.first?.id }
    }

    var selectedIndex: Int? { items.firstIndex { $0.id == selection } }

    func move(_ delta: Int) {
        guard !items.isEmpty else { return }
        let i = min(max((selectedIndex ?? 0) + delta, 0), items.count - 1)
        withAnimation(Motion.select) { selection = items[i].id }
    }

    func selectEdge(last: Bool) {
        withAnimation(Motion.select) { selection = (last ? items.last : items.first)?.id }
    }

    func pasteSelected(plain: Bool) {
        guard let i = selectedIndex else { return }
        onPaste?(items[i], plain)
    }

    /// ⌘1–⌘9: só os 9 primeiros.
    func paste(index: Int, plain: Bool) {
        guard items.indices.contains(index) else { return }
        selection = items[index].id
        onPaste?(items[index], plain)
    }

    func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation(Motion.toastIn) { toast = text }
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: Motion.toastHold)
            guard !Task.isCancelled else { return }
            withAnimation(Motion.toastOut) { self?.toast = nil }
        }
    }
}
