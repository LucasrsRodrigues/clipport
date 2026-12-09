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
            let menu = StatusMenu(services: services)
            menu.openShelf = { [weak shelf] in shelf?.show() }
            menu.openStack = { [weak stack] in stack?.open(byHotkey: true) }
            statusMenu = menu

            if !GlobalHotKeys.shared.register(1, .shelf, handler: { [weak shelf] in shelf?.toggle() }) {
                NSLog("Clipport: ⇧⌘V já está em uso por outro app")
            }
            // ⇧⌘C: com a prateleira aberta, adiciona o cartão; senão abre/fecha a Pilha.
            GlobalHotKeys.shared.register(2, .stack) { [weak shelf, weak stack] in
                if shelf?.addSelectedToStack() == true { return }
                stack?.toggle()
            }

            if demo {
                shelf.show()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) {
                    shelf.applyDemo(args)
                    if args.contains("--stack") { stack.applyDemo(empty: args.contains("--empty")) }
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
}
