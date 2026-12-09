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
    private let services: AppServices
    private let model: ShelfModel
    private let panel: ShelfWindow
    private weak var searchField: NSTextField?
    private var hideTask: Task<Void, Never>?
    private var changeObserver: Any?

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

        let host = NSHostingView(rootView: ShelfView(model: model) { [weak self] f in self?.searchField = f })
        host.sizingOptions = []
        panel.contentView = host

        model.onPaste = { [weak self] item, plain in self?.paste(item, plain: plain) }
        changeObserver = NotificationCenter.default.addObserver(
            forName: AppServices.didChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                guard let self, self.panel.isVisible else { return }
                self.model.reload(animated: true)
            }
        }
    }

    public func toggle() { isVisible ? hide() : show() }

    /// Na tela do cursor, presa à borda de baixo com 16 pt de margem.
    public func show() {
        hideTask?.cancel()
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let area = screen?.visibleFrame else { return }
        let margin: CGFloat = 16
        panel.setFrame(NSRect(x: area.minX + margin, y: area.minY + margin,
                              width: area.width - 2 * margin, height: CP.sizeShelfH), display: false)
        model.query = ""
        model.reload()
        model.selection = model.items.first?.id
        model.toast = nil
        model.presented = false
        panel.orderFrontRegardless()
        panel.makeKey()
        if let searchField { panel.makeFirstResponder(searchField) }
        DispatchQueue.main.async { [model] in
            withAnimation(Motion.shelfIn) { model.presented = true }
        }
    }

    public func hide(animated: Bool = true) {
        guard panel.isVisible else { return }
        if !animated {
            model.presented = false
            panel.orderOut(nil)
            return
        }
        withAnimation(Motion.shelfOut) { model.presented = false }
        hideTask?.cancel()
        hideTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(170))
            guard !Task.isCancelled else { return }
            self?.panel.orderOut(nil)
        }
    }

    /// Clique fora fecha.
    public func windowDidResignKey(_ notification: Notification) {
        if model.presented { hide() }
    }

    // MARK: - Colar

    /// Fecha, devolve o teclado ao app da frente e manda ⌘V depois de 60 ms (Figma 01 [3]).
    /// Sem a permissão de Acessibilidade: copia e avisa, sem fechar.
    private func paste(_ item: ClipItem, plain: Bool) {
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

    // MARK: - Teclado (Figma 01 [2] e [3])

    private static let digitKeys: [UInt16: Int] = [
        UInt16(kVK_ANSI_1): 0, UInt16(kVK_ANSI_2): 1, UInt16(kVK_ANSI_3): 2, UInt16(kVK_ANSI_4): 3,
        UInt16(kVK_ANSI_5): 4, UInt16(kVK_ANSI_6): 5, UInt16(kVK_ANSI_7): 6, UInt16(kVK_ANSI_8): 7,
        UInt16(kVK_ANSI_9): 8,
    ]

    private func handleKey(_ e: NSEvent) -> Bool {
        let mods = e.modifierFlags.intersection([.command, .shift, .option, .control])
        let cmd = mods.contains(.command)
        let shift = mods.contains(.shift)
        switch Int(e.keyCode) {
        case kVK_Escape:
            hide()
        case kVK_LeftArrow:
            if cmd { return true } // trocar de pinboard: Onda 3
            model.move(-1)
        case kVK_RightArrow:
            if cmd { return true }
            model.move(1)
        case kVK_UpArrow where cmd, kVK_Home:
            model.selectEdge(last: false)
        case kVK_DownArrow where cmd, kVK_End:
            model.selectEdge(last: true)
        case kVK_Return, kVK_ANSI_KeypadEnter:
            model.pasteSelected(plain: shift)
        case kVK_ANSI_F where cmd:
            if let searchField { panel.makeFirstResponder(searchField); searchField.selectText(nil) }
        default:
            if cmd, let i = Self.digitKeys[e.keyCode] {
                model.paste(index: i, plain: shift)
                return true
            }
            // Qualquer letra vai para a busca (o campo já tem o foco quando a prateleira abre).
            if let searchField, panel.firstResponder !== searchField.currentEditor() {
                panel.makeFirstResponder(searchField)
            }
            return false
        }
        return true
    }
}

