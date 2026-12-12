import AppKit
import DesignSystem
import Paste
import Store
import SwiftUI

/// Painel da Pilha: flutua no canto superior direito sem roubar o teclado do app da frente,
/// porque é lá que a pessoa aperta ⌘V (Figma 04 [1]).
final class StackWindow: NSPanel {
    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

/// Aceita o primeiro clique (o painel nunca vira janela principal).
final class FirstMouseHostingView<Content: View>: NSHostingView<Content> {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

@MainActor
public final class StackController {
    private let services: AppServices
    let model: StackModel
    private let panel: StackWindow
    private var monitor: Any?
    private var top: CGPoint = .zero

    public var isOpen: Bool { model.isOpen }

    public init(services: AppServices) {
        self.services = services
        model = StackModel(services: services)
        panel = StackWindow(contentRect: NSRect(x: 0, y: 0, width: 320, height: 200),
                            styleMask: [.nonactivatingPanel, .borderless, .fullSizeContentView],
                            backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .statusBar
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        let host = FirstMouseHostingView(rootView: StackView(model: model, onClose: { [weak self] in self?.close() }))
        host.sizingOptions = []
        panel.contentView = host

        model.onEmptied = { [weak self] in self?.close() }
        services.onCapturedItem = { [weak self] item in
            guard let self, self.model.isOpen else { return }
            self.model.add(item)
        }
        observeSize()
    }

    public func toggle() { model.isOpen ? close() : open(byHotkey: true) }

    /// Só para conferir o visual (`--stack`, `--empty`): a pilha da tela 04.
    func applyDemo(empty: Bool) {
        open(byHotkey: false)
        guard !empty, let items = try? services.store.recent(limit: 10) else { return }
        for kind in ["text", "link", "code", "color"] {
            if let item = items.first(where: { $0.kindRaw == kind }) { model.add(item) }
        }
        model.didPaste()
    }

    /// Canto superior direito da tela do cursor, 14 pt das bordas.
    public func open(byHotkey: Bool) {
        if !model.isOpen {
            let mouse = NSEvent.mouseLocation
            let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
            guard let area = screen?.visibleFrame else { return }
            top = CGPoint(x: area.maxX - 14 - 320, y: area.maxY - 14)
            model.openedByHotkey = byHotkey
            model.isOpen = true
            resize()
            panel.alphaValue = 0
            panel.orderFrontRegardless()
            // Entrada: fade + 8 pt de cima · 180 ms easeOut.
            let final = panel.frame
            panel.setFrame(final.offsetBy(dx: 0, dy: Motion.reduceMotion ? 0 : 8), display: false)
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = Motion.reduceMotion ? 0.12 : 0.18
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().alphaValue = 1
                panel.animator().setFrame(final, display: true)
            }
            startMonitor()
            if let combo = Shortcut.pasteAll.combo { GlobalHotKeys.shared.register(3, combo) { [weak self] in
                guard let self, self.model.isOpen else { return }
                Task { await self.model.pasteAll() }
            }
            }
        } else if !byHotkey {
            model.openedByHotkey = false
        }
        model.syncPasteboard()
    }

    /// Adicionar à Pilha (menu do cartão, ⇧⌘C na prateleira).
    public func add(_ item: ClipItem) {
        open(byHotkey: false)
        model.add(item)
    }

    /// Esc/× fecha e mantém a pilha para depois.
    public func close() {
        guard model.isOpen else { return }
        model.isOpen = false
        stopMonitor()
        GlobalHotKeys.shared.unregister(3)
        NSAnimationContext.runAnimationGroup({ ctx in
            ctx.duration = 0.16
            panel.animator().alphaValue = 0
        }, completionHandler: { [weak self] in
            MainActor.assumeIsolated {
                guard let self, !self.model.isOpen else { return }
                self.panel.orderOut(nil)
            }
        })
    }

    // MARK: - ⌘V noutro app

    /// Vê o ⌘V que a pessoa aperta em outro app (exige a permissão de Acessibilidade).
    /// O ⌘V que o próprio Clipport manda não conta.
    private func startMonitor() {
        guard monitor == nil, PasteSender.isTrusted else { return }
        monitor = NSEvent.addGlobalMonitorForEvents(matching: .keyDown) { [weak self] e in
            let mods = e.modifierFlags.intersection([.command, .shift, .option, .control])
            guard mods == .command, e.charactersIgnoringModifiers?.lowercased() == "v" else { return }
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    guard let self, self.model.isOpen,
                          Date().timeIntervalSince(PasteSender.lastSyntheticPaste) > 0.4 else { return }
                    self.model.didPaste()
                }
            }
        }
    }

    private func stopMonitor() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    // MARK: - Tamanho pelo conteúdo

    private func observeSize() {
        withObservationTracking {
            _ = model.count
            _ = model.pasted.count
            _ = model.toast
            _ = model.isOpen
        } onChange: { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.resize()
                    self?.observeSize()
                }
            }
        }
    }

    private func resize() {
        guard model.isOpen else { return }
        let h = StackView.height(entries: model.count, pasted: model.pasted.count, trusted: PasteSender.isTrusted)
        panel.setFrame(NSRect(x: top.x, y: top.y - h, width: 320, height: h), display: true, animate: false)
    }
}

/// Figma 04 (Pilha) e 09e (Pilha vazia).
struct StackView: View {
    @Bindable var model: StackModel
    let onClose: () -> Void

    static let rowH: CGFloat = 36
    static func height(entries: Int, pasted: Int, trusted: Bool) -> CGFloat {
        if entries == 0 && pasted == 0 { return 160 }
        let list = min(CGFloat(entries) * (rowH + 2) + CGFloat(pasted) * 28, 380)
        return 44 + 34 + list + 12 + 50 + 44 + (trusted ? 0 : 6)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            if model.isEmpty && model.pasted.isEmpty {
                empty
            } else {
                plainToggle
                list
                Divider().padding(.horizontal, 12).padding(.top, 6)
                footer
            }
        }
        .frame(width: 320)
        .frame(maxHeight: .infinity, alignment: .top)
        .background {
            ZStack { VisualEffect(); Color.cp.bgShelf }
        }
        .clipShape(RoundedRectangle(cornerRadius: CP.radiusCard, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: CP.radiusCard, style: .continuous)
                .strokeBorder(Color.cp.borderCard, lineWidth: CP.strokeHairline)
        }
        .overlay(alignment: .bottom) { toast }
    }

    private var header: some View {
        HStack(spacing: 8) {
            Image(systemName: "square.stack.3d.up.fill").font(.system(size: 13)).foregroundStyle(Color.cp.accent)
            Text("Pilha").font(.system(size: 13, weight: .semibold))
            if !model.isEmpty {
                Text(model.count == 1 ? "1 item" : "\(model.count) itens")
                    .font(.system(size: 12)).foregroundStyle(Color.cp.labelSecondary)
            }
            Spacer()
            Button(action: onClose) {
                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.cp.labelSecondary)
                    .frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Fechar (a pilha fica guardada)")
        }
        .padding(EdgeInsets(top: 12, leading: 14, bottom: 8, trailing: 10))
        .frame(height: 44)
    }

    private var empty: some View {
        VStack(spacing: 8) {
            Image(systemName: "square.stack.3d.up").font(.system(size: 26)).foregroundStyle(Color.cp.labelTertiary)
            Text("Copie ou adicione itens para colar em ordem")
                .font(.system(size: 12)).foregroundStyle(Color.cp.labelSecondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 30)
        .padding(.top, 14)
    }

    private var plainToggle: some View {
        HStack(spacing: 8) {
            Image(systemName: "textformat.characters").font(.system(size: 12)).foregroundStyle(Color.cp.labelSecondary).frame(width: 16)
            Text("Colar como texto simples").font(.system(size: 13))
            Spacer()
            Toggle("", isOn: $model.plain).toggleStyle(.switch).controlSize(.mini).labelsHidden()
        }
        .padding(.horizontal, 14)
        .frame(height: 34)
    }

    private var list: some View {
        List {
            ForEach(Array(model.entries.enumerated()), id: \.element.id) { i, entry in
                StackRow(index: i + 1, entry: entry, isNext: i == 0) { model.remove(entry.id) }
                    .listRowInsets(EdgeInsets(top: 1, leading: 0, bottom: 1, trailing: 0))
                    .listRowSeparator(.hidden)
                    .listRowBackground(Color.clear)
            }
            .onMove { model.move(from: $0, to: $1) }
            ForEach(model.pasted) { p in
                HStack(spacing: 8) {
                    Image(systemName: "checkmark").font(.system(size: 11)).frame(width: 34)
                    Text("\(p.label) — colado").font(.system(size: 12)).lineLimit(1)
                    Spacer()
                }
                .foregroundStyle(Color.cp.labelSecondary)
                .opacity(0.45)
                .frame(height: 26)
                .listRowInsets(EdgeInsets(top: 1, leading: 0, bottom: 1, trailing: 0))
                .listRowSeparator(.hidden)
                .listRowBackground(Color.clear)
                .transition(.opacity)
            }
        }
        .listStyle(.plain)
        .scrollContentBackground(.hidden)
        .padding(.horizontal, 8)
        .frame(height: min(CGFloat(model.count) * (Self.rowH + 2) + CGFloat(model.pasted.count) * 28, 380))
    }

    private var footer: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Button { model.reverse() } label: {
                    Label("Inverter", systemImage: "arrow.up.arrow.down").font(.system(size: 12, weight: .medium))
                        .fixedSize()
                }
                .buttonStyle(ShelfButtonStyle(filled: true))
                .disabled(model.count < 2)
                if !PasteSender.isTrusted {
                    Button("Próximo") { model.manualNext() }
                        .buttonStyle(ShelfButtonStyle(filled: true))
                        .font(.system(size: 12, weight: .medium))
                        .fixedSize()
                        .disabled(model.isEmpty)
                }
                Spacer(minLength: 4)
                if PasteSender.isTrusted { KeyCap(text: Shortcut.pasteAll.label) }
                Button("Colar tudo") { Task { await model.pasteAll() } }
                    .buttonStyle(ShelfButtonStyle(filled: true, accent: true))
                    .font(.system(size: 12, weight: .medium))
                    .fixedSize()
                    .disabled(model.isEmpty)
            }
            Text(PasteSender.isTrusted
                 ? "⌘V cola o próximo e o tira da pilha. Copie mais coisas para entrarem no fim. Esc fecha e mantém os itens."
                 : "Sem a permissão de Acessibilidade: cole com ⌘V e toque em Próximo para pôr o seguinte.")
                .font(.system(size: 10)).foregroundStyle(Color.cp.labelSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(EdgeInsets(top: 10, leading: 12, bottom: 12, trailing: 12))
    }

    @ViewBuilder private var toast: some View {
        if let text = model.toast {
            Text(text)
                .font(.system(size: 11, weight: .medium)).foregroundStyle(.white).lineLimit(1)
                .padding(EdgeInsets(top: 5, leading: 10, bottom: 5, trailing: 10))
                .background(Color.black.opacity(0.78), in: Capsule())
                .padding(.bottom, 8)
                .padding(.horizontal, 12)
                .transition(.move(edge: .bottom).combined(with: .opacity))
        }
    }
}

struct StackRow: View {
    let index: Int
    let entry: StackModel.Entry
    let isNext: Bool
    let onRemove: () -> Void

    var body: some View {
        let style = KindStyle.of(entry.clip.kindRaw)
        HStack(spacing: 8) {
            Image(systemName: "line.3.horizontal").font(.system(size: 10)).foregroundStyle(Color.cp.labelTertiary)
                .frame(width: 14)
                .help("Arraste para reordenar")
            Text("\(index)").font(.system(size: 12, weight: isNext ? .semibold : .regular).monospacedDigit())
                .foregroundStyle(isNext ? Color.cp.accent : Color.cp.labelSecondary)
                .frame(width: 14)
            Image(systemName: style.symbol).font(.system(size: 11)).foregroundStyle(Color.cp.labelSecondary)
            Text(StackModel.label(entry.clip)).font(.system(size: 13)).lineLimit(1)
            Spacer(minLength: 4)
            Button(action: onRemove) {
                Image(systemName: "xmark").font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.cp.labelTertiary)
                    .frame(width: 20, height: 20).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Tirar da pilha")
        }
        .padding(.horizontal, 8)
        .frame(height: StackView.rowH)
        .background(isNext ? Color.cp.bgSelected : Color.clear, in: RoundedRectangle(cornerRadius: CP.radiusField, style: .continuous))
    }
}
