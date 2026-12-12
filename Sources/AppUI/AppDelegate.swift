import AppKit
import Paste
import Store

/// Liga tudo ao abrir. O app vive na barra de menus (LSUIElement), sem ícone no Dock.
/// `--demo` abre com um histórico de exemplo em memória (o do Figma) e já mostra a prateleira.
@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var services: AppServices?
    private var statusMenu: StatusMenu?
    private var shelf: ShelfController?
    private var stack: StackController?
    private var settings: SettingsWindowController?
    private var welcome: WelcomeWindowController?

    public override init() { super.init() }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        let args = ProcessInfo.processInfo.arguments
        let demo = args.contains("--demo")
        NSLog("Clipport: Acessibilidade %@", PasteSender.isTrusted ? "concedida" : "não concedida")
        if let i = args.firstIndex(of: "--appearance"), args.indices.contains(i + 1) {
            NSApp.appearance = NSAppearance(named: args[i + 1] == "dark" ? .darkAqua : .aqua)
        }
        do {
            let store = try demo ? ClipStore(directory: nil) : ClipStore()
            if demo { try DemoData.seed(store) }
            let services = AppServices(store: store)
            services.start()
            self.services = services

            let shelf = ShelfController(services: services)
            self.shelf = shelf
            let stack = StackController(services: services)
            self.stack = stack
            shelf.connectStack(stack)
            let settings = SettingsWindowController(services: services)
            self.settings = settings
            shelf.model.onOpenSettings = { [weak settings] in settings?.show() }
            let menu = StatusMenu(services: services)
            menu.openShelf = { [weak shelf] in shelf?.show() }
            menu.openStack = { [weak stack] in stack?.open(byHotkey: true) }
            menu.openSettings = { [weak settings] in settings?.show() }
            menu.applyIconVisibility()
            statusMenu = menu
            NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak menu] _ in
                MainActor.assumeIsolated { menu?.applyIconVisibility() }
            }

            // Item não guardado (09d): toast na prateleira, só se ela estiver aberta.
            services.onSkipped = { [weak shelf] notice in
                guard let shelf, shelf.isVisible else { return }
                shelf.model.showToast(notice.text, symbol: notice.symbol, hold: .milliseconds(1600))
            }

            registerShortcuts()
            NotificationCenter.default.addObserver(forName: Shortcut.didChange, object: nil, queue: .main) { [weak self] _ in
                MainActor.assumeIsolated { self?.registerShortcuts() }
            }

            // Primeira abertura (Figma 08). A captura já está ligada.
            if !demo && WelcomeWindowController.shouldShow {
                let w = WelcomeWindowController(services: services)
                w.onStart = { [weak shelf] in shelf?.show() }
                welcome = w
                w.show()
            }

            if demo {
                shelf.show()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    shelf.applyDemo(args)
                    if args.contains("--stack") { stack.applyDemo(empty: args.contains("--empty")) }
                    if args.contains("--paused") { services.pause(.oneHour) }
                    if let i = args.firstIndex(of: "--settings"), args.indices.contains(i + 1) {
                        shelf.hide(animated: false)
                        settings.show(tab: SettingsView.Tab(rawValue: args[i + 1]) ?? .general)
                    }
                    if args.contains("--welcome") {
                        shelf.hide(animated: false)
                        let w = WelcomeWindowController(services: services)
                        self.welcome = w
                        w.show()
                    }
                    if args.contains("--skipped") {
                        shelf.model.showToast(AppServices.SkipNotice.concealed(app: "Keyport").text,
                                              symbol: "shield", hold: .seconds(30))
                    }
                }
            }
        } catch {
            let alert = NSAlert()
            alert.messageText = "O Clipport não conseguiu abrir o histórico"
            alert.informativeText = error.localizedDescription
            alert.runModal()
            NSApp.terminate(nil)
        }
    }

    /// Atalhos globais 1 e 2 vêm dos Ajustes (o 3 só existe com a Pilha aberta).
    private func registerShortcuts() {
        guard let shelf, let stack else { return }
        GlobalHotKeys.shared.unregister(1)
        GlobalHotKeys.shared.unregister(2)
        if let combo = Shortcut.shelf.combo,
           !GlobalHotKeys.shared.register(1, combo, handler: { [weak shelf] in shelf?.toggle() }) {
            NSLog("Clipport: o atalho da prateleira já está em uso por outro app")
        }
        // ⇧⌘C: com a prateleira aberta, adiciona o cartão; senão abre/fecha a Pilha.
        if let combo = Shortcut.stack.combo {
            GlobalHotKeys.shared.register(2, combo) { [weak shelf, weak stack] in
                if shelf?.addSelectedToStack() == true { return }
                stack?.toggle()
            }
        }
    }
}
