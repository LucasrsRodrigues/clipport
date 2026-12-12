import AppKit
import DesignSystem
import Store
import SwiftUI

/// Ícone e menu da barra (Figma, seção 06 Barra de menu). NSMenu nativo, montado na hora de abrir.
@MainActor
public final class StatusMenu: NSObject, NSMenuDelegate {
    private let services: AppServices
    private let item = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)
    private let menu = NSMenu()
    private var recents: [ClipItem] = []
    private var observer: Any?

    /// "Abrir Clipport" (⇧⌘V).
    public var openShelf: (() -> Void)?
    /// "Abrir Pilha" (⇧⌘C).
    public var openStack: (() -> Void)?
    /// "Ajustes…" (⌘,).
    public var openSettings: (() -> Void)?

    public init(services: AppServices) {
        self.services = services
        super.init()
        item.button?.image = ClipportMenuBarIcon.templateImage
        item.button?.imagePosition = .imageLeading
        item.button?.toolTip = "Clipport"
        menu.delegate = self
        menu.autoenablesItems = false
        item.menu = menu
        services.onCapture = { [weak self] in self?.pulse() }
        updateButton()
        // Atualiza o ícone quando a pausa muda (inclusive quando volta sozinha).
        observe()
    }

    private func observe() {
        withObservationTracking {
            _ = services.isPaused
            _ = services.pausedUntil
        } onChange: { [weak self] in
            DispatchQueue.main.async {
                MainActor.assumeIsolated {
                    self?.updateButton()
                    self?.observe()
                }
            }
        }
    }

    /// Pausado: ícone a 40 % e, se houver prazo, "pausado até HH:MM" ao lado (Figma 06b).
    private func updateButton() {
        guard let button = item.button else { return }
        button.alphaValue = services.isPaused ? 0.4 : 1
        if services.isPaused, let until = services.pausedUntil {
            button.title = " pausado até \(until.formatted(date: .omitted, time: .shortened))"
            button.font = .menuBarFont(ofSize: 0)
        } else {
            button.title = ""
        }
    }

    /// Pulso ao copiar: escala 1 → 0,85 → 1 em 0,24 s (desligado com Reduzir movimento).
    private func pulse() {
        guard !Motion.reduceMotion, let button = item.button else { return }
        button.wantsLayer = true
        guard let layer = button.layer else { return }
        let frame = layer.frame
        layer.anchorPoint = CGPoint(x: 0.5, y: 0.5)
        layer.position = CGPoint(x: frame.midX, y: frame.midY)
        let a = CAKeyframeAnimation(keyPath: "transform.scale")
        a.values = [1, Motion.statusPulseScale, 1]
        a.keyTimes = [0, 0.5, 1]
        a.duration = Motion.statusPulseDuration
        a.timingFunctions = [CAMediaTimingFunction(name: .easeOut), CAMediaTimingFunction(name: .easeIn)]
        layer.add(a, forKey: "pulse")
    }

    // MARK: - Menu

    public func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        menu.addItem(headerItem())
        menu.addItem(.separator())

        menu.addItem(action("Abrir Clipport", symbol: "clipboard", selector: #selector(openShelfChosen), key: "V", mods: [.command, .shift]))
        menu.addItem(action("Abrir Pilha", symbol: "square.stack.3d.up", selector: #selector(openStackChosen), key: "C", mods: [.command, .shift]))

        recents = services.recent(limit: 5)
        menu.addItem(.separator())
        menu.addItem(.sectionHeader(title: "Recentes"))
        if recents.isEmpty {
            let empty = NSMenuItem(title: "Nada copiado ainda", action: nil, keyEquivalent: "")
            empty.isEnabled = false
            menu.addItem(empty)
        }
        for (i, clip) in recents.enumerated() {
            let mi = NSMenuItem(title: Self.menuTitle(for: clip), action: #selector(pasteRecent(_:)), keyEquivalent: "\(i + 1)")
            mi.keyEquivalentModifierMask = [.command]
            mi.target = self
            mi.tag = i
            mi.image = KindStyle.of(clip.kindRaw).menuImage()
            mi.toolTip = clip.sourceAppName.map { "Copiado de \($0)" }
            menu.addItem(mi)
        }

        menu.addItem(.separator())
        if services.isPaused {
            menu.addItem(action("Retomar captura", symbol: "play", selector: #selector(resume)))
        } else {
            let pause = action("Pausar captura", symbol: "pause", selector: nil)
            let sub = NSMenu()
            for (i, option) in AppServices.PauseOption.allCases.enumerated() {
                let mi = NSMenuItem(title: option.title, action: #selector(pauseChosen(_:)), keyEquivalent: "")
                mi.target = self
                mi.tag = i
                sub.addItem(mi)
            }
            pause.submenu = sub
            menu.addItem(pause)
        }
        let ignore = action("Ignorar a próxima cópia", symbol: "eye.slash", selector: #selector(toggleIgnoreNext))
        ignore.state = services.ignoreNext ? .on : .off
        menu.addItem(ignore)

        menu.addItem(.separator())
        menu.addItem(action("Ajustes…", symbol: "gearshape", selector: #selector(settings), key: ",", mods: [.command]))
        menu.addItem(action("Sobre o Clipport", symbol: nil, selector: #selector(about)))
        menu.addItem(action("Sair do Clipport", symbol: nil, selector: #selector(quit), key: "q", mods: [.command]))
    }

    /// Cabeçalho: "Clipport" e, à direita, o estado com a contagem (Figma: "Capturando · 1.284 itens").
    private func headerItem() -> NSMenuItem {
        let header = NSMenuItem()
        let view = NSHostingView(rootView: MenuHeader(paused: services.isPaused, count: services.itemCount))
        view.frame = NSRect(x: 0, y: 0, width: 300, height: 26)
        header.view = view
        return header
    }

    private func action(_ title: String, symbol: String?, selector: Selector? = nil, key: String = "",
                        mods: NSEvent.ModifierFlags = [], enabled: Bool = true) -> NSMenuItem {
        let mi = NSMenuItem(title: title, action: selector, keyEquivalent: key.lowercased())
        mi.keyEquivalentModifierMask = mods
        mi.target = self
        mi.isEnabled = enabled
        if let symbol { mi.image = NSImage(systemSymbolName: symbol, accessibilityDescription: nil) }
        return mi
    }

    private func action(_ title: String, symbol: String?, key: String, mods: NSEvent.ModifierFlags, enabled: Bool) -> NSMenuItem {
        action(title, symbol: symbol, selector: nil, key: key, mods: mods, enabled: enabled)
    }

    static func menuTitle(for clip: ClipItem) -> String {
        let oneLine = (clip.title ?? clip.text).replacingOccurrences(of: "\n", with: " ")
            .trimmingCharacters(in: .whitespaces)
        let shown = clip.kindRaw == "link" ? oneLine.replacingOccurrences(of: #"^https?://(www\.)?"#, with: "", options: .regularExpression) : oneLine
        return shown.count > 38 ? String(shown.prefix(37)) + "…" : shown
    }

    // MARK: - Ações

    @objc private func pasteRecent(_ sender: NSMenuItem) {
        guard recents.indices.contains(sender.tag) else { return }
        let clip = recents[sender.tag]
        // Espera o menu fechar e o app de antes voltar a receber teclas.
        Task {
            try? await Task.sleep(for: .milliseconds(60))
            await services.paste(clip)
        }
    }

    @objc private func pauseChosen(_ sender: NSMenuItem) {
        services.pause(AppServices.PauseOption.allCases[sender.tag])
    }

    @objc private func openShelfChosen() {
        // Espera o menu fechar antes de mostrar o painel.
        DispatchQueue.main.async { [weak self] in self?.openShelf?() }
    }

    @objc private func openStackChosen() {
        DispatchQueue.main.async { [weak self] in self?.openStack?() }
    }

    @objc private func resume() { services.resume() }
    @objc private func toggleIgnoreNext() { services.ignoreNext.toggle() }

    @objc private func settings() { openSettings?() }

    /// Ajustes → "Mostrar ícone na barra de menu".
    public func applyIconVisibility() {
        item.isVisible = UserDefaults.standard.bool(forKey: Prefs.showMenuBarIcon)
    }

    @objc private func about() {
        NSApp.activate()
        NSApp.orderFrontStandardAboutPanel(nil)
    }

    @objc private func quit() { NSApp.terminate(nil) }
}

/// Cabeçalho do menu, no estilo do Figma.
struct MenuHeader: View {
    let paused: Bool
    let count: Int
    var body: some View {
        HStack(spacing: 6) {
            Text("Clipport").font(.system(size: 13, weight: .semibold))
            Spacer()
            Circle().fill(paused ? Color.cp.statusPaused : Color.cp.statusSuccess).frame(width: 6, height: 6)
            Text("\(paused ? "Pausado" : "Capturando") · \(count.formatted()) \(count == 1 ? "item" : "itens")")
                .font(.system(size: 11)).foregroundStyle(Color.cp.labelSecondary)
        }
        .padding(.horizontal, 14)
        .frame(height: 26)
    }
}
