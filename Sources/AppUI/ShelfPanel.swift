import AppKit
import Carbon.HIToolbox
import DesignSystem
import Paste
import Store
import SwiftUI

/// Painel que não ativa o app (Figma 01 [1]): o app da frente continua ativo e recebe o ⌘V,
/// mas o teclado vem para cá enquanto a prateleira está aberta.
final class ShelfWindow: NSPanel {
    /// Teclas da prateleira; devolve true quando tratou a tecla.
    var keyHandler: ((NSEvent) -> Bool)?

    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    override func sendEvent(_ event: NSEvent) {
        if event.type == .keyDown, keyHandler?(event) == true { return }
        super.sendEvent(event)
    }
}

/// Abre, fecha e cuida do teclado da prateleira.
@MainActor
public final class ShelfController: NSObject, NSWindowDelegate {
    static let saveEditor = Notification.Name("app.clipport.saveEditor")

    private let services: AppServices
    let model: ShelfModel
    private let panel: ShelfWindow
    private weak var searchField: NSTextField?
    private var hideTask: Task<Void, Never>?
    private var changeObserver: Any?
    /// Área da tela onde a prateleira está (para crescer quando abre uma camada).
    private var area: NSRect = .zero

    public var isVisible: Bool { panel.isVisible && model.presented }

    public init(services: AppServices) {
        self.services = services
        model = ShelfModel(services: services)
        panel = ShelfWindow(contentRect: NSRect(x: 0, y: 0, width: 1200, height: CP.sizeShelfH),
                            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                            backing: .buffered, defer: true)
        super.init()
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovable = false
        panel.animationBehavior = .none
        panel.delegate = self
        panel.keyHandler = { [weak self] e in self?.handleKey(e) ?? false }

        let host = NSHostingView(rootView: ShelfRoot(model: model) { [weak self] f in self?.searchField = f })
        host.sizingOptions = []
        panel.contentView = host

        model.onPaste = { [weak self] item, plain in self?.paste(item, plain: plain) }
        model.onOverlayChange = { [weak self] open in self?.layout(overlay: open) }
        model.focusSearch = { [weak self] in self?.focusSearch() }
        changeObserver = NotificationCenter.default.addObserver(
            forName: AppServices.didChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.panel.isVisible, self.model.renaming == nil else { return }
                self.model.reload(animated: true)
            }
        }
    }

    public func toggle() { isVisible ? hide() : show() }

    /// Com a prateleira aberta, ⇧⌘C adiciona o cartão selecionado à Pilha.
    public func addSelectedToStack() -> Bool {
        guard isVisible, let item = model.selectedItem else { return false }
        model.addToStack(item)
        return true
    }

    public func connectStack(_ stack: StackController) {
        model.onOpenStack = { [weak stack] in stack?.open(byHotkey: false) }
        model.onAddToStack = { [weak stack] item in stack?.add(item) }
    }

    /// Só para conferir o visual: `--tab Trabalho`, `--overlay filters|pinboard|quicklook|editor|confirm|menu`,
    /// `--select N`, `--query texto`.
    public func applyDemo(_ args: [String]) {
        func value(_ flag: String) -> String? {
            args.firstIndex(of: flag).flatMap { args.indices.contains($0 + 1) ? args[$0 + 1] : nil }
        }
        if let name = value("--tab"), let board = model.pinboards.first(where: { $0.name == name }) { model.selectTab(board.id) }
        if let q = value("--query") { model.query = q }
        if let n = value("--select").flatMap(Int.init), model.items.indices.contains(n) { model.selection = model.items[n].id }
        switch value("--overlay") {
        case "filters": model.filter.date = .month; model.overlay = .filters
        case "pinboard": model.overlay = .pinboardEditor(editing: nil)
        case "quicklook": model.overlay = .quickLook
        case "editor": if let item = model.selectedItem { model.startEdit(item) }
        case "confirm": if let item = model.selectedItem { model.requestDelete(item) }
        case "rename": if let item = model.selectedItem { model.startRename(item) }
        default: break
        }
    }

    /// Na tela do cursor, presa à borda de baixo com 16 pt de margem.
    public func show() {
        hideTask?.cancel()
        let mouse = NSEvent.mouseLocation
        let onCursor = UserDefaults.standard.string(forKey: Prefs.shelfScreen) != "main"
        let screen = (onCursor ? NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } : NSScreen.screens.first)
            ?? NSScreen.main
        guard let visible = screen?.visibleFrame else { return }
        area = visible
        model.overlay = nil
        model.renaming = nil
        model.clearToast()
        layout(overlay: false)
        model.clearSearch()
        model.refreshApps()
        model.reload()
        model.selection = model.items.first?.id
        model.presented = false
        panel.orderFrontRegardless()
        panel.makeKey()
        focusSearch()
        DispatchQueue.main.async { [model] in
            withAnimation(Motion.shelfIn) { model.presented = true }
        }
    }

    /// Sem camada: só a prateleira (316 pt). Com camada: cresce para cima, até 480 pt + folga.
    private func layout(overlay: Bool) {
        let margin: CGFloat = 16
        let room = overlay ? min(520, area.height - CP.sizeShelfH - 2 * margin) : 0
        panel.setFrame(NSRect(x: area.minX + margin, y: area.minY + margin,
                              width: area.width - 2 * margin, height: CP.sizeShelfH + max(room, 0)), display: true)
    }

    public func hide(animated: Bool = true) {
        guard panel.isVisible else { return }
        model.renaming = nil
        if !animated {
            model.overlay = nil
            model.presented = false
            panel.orderOut(nil)
            return
        }
        model.overlay = nil
        withAnimation(Motion.shelfOut) { model.presented = false }
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(170))
            guard !Task.isCancelled else { return }
            self?.panel.orderOut(nil)
        }
    }

    private func focusSearch() {
        guard let searchField else { return }
        panel.makeFirstResponder(searchField)
        searchField.currentEditor()?.selectedRange = NSRange(location: searchField.stringValue.count, length: 0)
    }

    /// Clique fora fecha (o menu de contexto não tira o foco do painel).
    public func windowDidResignKey(_ notification: Notification) {
        if model.presented { hide() }
    }

    // MARK: - Colar

    /// Fecha, devolve o teclado ao app da frente e manda ⌘V depois de 60 ms (Figma 01 [3]).
    /// Sem a permissão de Acessibilidade: copia e avisa, sem fechar.
    private func paste(_ item: ClipItem, plain: Bool) {
        // Ajustes → "Colar itens no: Área de transferência": só copia e fecha.
        guard Prefs.pasteIntoApp else {
            services.copy(item, plain: plain)
            hide(animated: true)
            return
        }
        guard PasteSender.isTrusted else {
            services.copy(item, plain: plain)
            model.showToast("Copiado — cole com ⌘V")
            services.requestTrustOnce()
            return
        }
        hide(animated: false)
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            await services.paste(item, plain: plain)
        }
    }

    // MARK: - Teclado (Figma 01 [2], 02 [4], 03, 05)

    private static let digitKeys: [UInt16: Int] = [
        UInt16(kVK_ANSI_1): 0, UInt16(kVK_ANSI_2): 1, UInt16(kVK_ANSI_3): 2, UInt16(kVK_ANSI_4): 3,
        UInt16(kVK_ANSI_5): 4, UInt16(kVK_ANSI_6): 5, UInt16(kVK_ANSI_7): 6, UInt16(kVK_ANSI_8): 7,
        UInt16(kVK_ANSI_9): 8,
    ]

    private func handleKey(_ e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection([.command, .shift, .option, .control])
        let cmd = mods.contains(.command)
        let shift = mods.contains(.shift)
        let key = Int(e.keyCode)

        // Campos de texto abertos (renomear, novo pinboard, editor, confirmação): só esc e salvar.
        if model.renaming != nil {
            if key == kVK_Escape { model.cancelRename(); return true }
            return false
        }
        switch model.overlay {
        case .pinboardEditor, .confirm:
            if key == kVK_Escape { model.overlay = nil; focusSearch(); return true }
            if case .confirm(let c) = model.overlay, key == kVK_Return { model.confirm(c); return true }
            return false
        case .editor:
            if key == kVK_Escape { model.overlay = nil; focusSearch(); return true }
            if cmd, key == kVK_ANSI_S || key == kVK_Return {
                NotificationCenter.default.post(name: Self.saveEditor, object: nil)
                return true
            }
            return false
        case .quickLook:
            return handleQuickLookKey(key, cmd: cmd, shift: shift)
        case .filters, nil:
            break
        }

        switch key {
        case kVK_Escape:
            // Esc fecha a camada, depois limpa a busca, depois fecha a prateleira (Figma 02 [1]).
            if model.overlay != nil { model.overlay = nil }
            else if model.isSearching { model.clearSearch() }
            else { hide() }
        case kVK_LeftArrow:
            if cmd { model.switchTab(-1) } else { model.move(-1) }
        case kVK_RightArrow:
            if cmd { model.switchTab(1) } else { model.move(1) }
        case kVK_UpArrow where cmd, kVK_Home:
            model.selectEdge(last: false)
        case kVK_DownArrow where cmd, kVK_End:
            model.selectEdge(last: true)
        case kVK_Return, kVK_ANSI_KeypadEnter:
            model.pasteSelected(plain: shift)
        case kVK_Space where !cmd && model.query.isEmpty:
            if model.selectedItem != nil { model.overlay = .quickLook }
        case kVK_Tab:
            model.completion?.apply()
        case kVK_Delete where !cmd:
            // ⌫ com o campo vazio tira a última ficha de filtro.
            if model.query.isEmpty, model.removeLastToken() { return true }
            return false
        case kVK_Delete where cmd:
            if let item = model.selectedItem { model.requestDelete(item) }
        case kVK_ANSI_F where cmd:
            focusSearch()
            searchField?.selectText(nil)
        case kVK_ANSI_N where cmd && shift:
            model.overlay = .pinboardEditor(editing: nil)
        case kVK_ANSI_E where cmd:
            if let item = model.selectedItem { model.startEdit(item) }
        case kVK_ANSI_R where cmd:
            if let item = model.selectedItem { model.startRename(item) }
        case kVK_ANSI_O where cmd:
            if let item = model.selectedItem, ShelfModel.canOpen(item) { model.open(item) }
        case kVK_ANSI_C where cmd && mods.contains(.option):
            if let item = model.selectedItem, item.kindRaw == "color" { model.copyRGB(item) }
        case kVK_ANSI_C where cmd:
            // Com texto marcado na busca, ⌘C copia o texto; senão, o cartão.
            if let editor = searchField?.currentEditor(), editor.selectedRange.length > 0 { return false }
            if let item = model.selectedItem { model.copy(item) }
        case kVK_ANSI_Z where cmd && !shift:
            if !model.undoDelete() { return false }
        case kVK_ANSI_T where cmd:
            // ⌘T pausa (até eu retomar) ou retoma a captura.
            if services.isPaused { services.resume() } else { services.pause(.untilResumed) }
        case kVK_ANSI_Comma where cmd:
            hide(animated: false)
            model.onOpenSettings?()
        case kVK_ANSI_G where cmd:
            // Limpa a busca e mostra o item no histórico, com a seleção nele.
            let keep = model.selection
            model.selectTab(nil)
            model.clearSearch()
            model.selection = keep
        default:
            if mods.subtracting(.shift) == Prefs.quickModifier, let i = Self.digitKeys[e.keyCode] {
                model.paste(index: i, plain: shift)
                return true
            }
            // Qualquer letra vai para a busca.
            if let searchField, panel.firstResponder !== searchField.currentEditor() {
                panel.makeFirstResponder(searchField)
            }
            return false
        }
        return true
    }

    /// Quick Look: Espaço/esc fecha, ← → troca de cartão, ↩ cola, ⌘C copia, ⌘E edita.
    private func handleQuickLookKey(_ key: Int, cmd: Bool, shift: Bool) -> Bool {
        switch key {
        case kVK_Space, kVK_Escape:
            model.overlay = nil
            focusSearch()
        case kVK_LeftArrow: model.move(-1)
        case kVK_RightArrow: model.move(1)
        case kVK_Return, kVK_ANSI_KeypadEnter: model.pasteSelected(plain: shift)
        case kVK_ANSI_C where cmd: if let item = model.selectedItem { model.copy(item) }
        case kVK_ANSI_E where cmd: if let item = model.selectedItem { model.startEdit(item) }
        case kVK_ANSI_O where cmd: if let item = model.selectedItem, ShelfModel.canOpen(item) { model.open(item) }
        default: return !cmd
        }
        return true
    }
}
