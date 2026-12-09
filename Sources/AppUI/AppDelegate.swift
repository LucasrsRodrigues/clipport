import AppKit
import Store

/// Liga tudo ao abrir. O app vive na barra de menus (LSUIElement), sem ícone no Dock.
/// `--demo` abre com um histórico de exemplo em memória (o do Figma) e já mostra a prateleira.
@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var services: AppServices?
    private var statusMenu: StatusMenu?
    private var shelf: ShelfController?

    public override init() { super.init() }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        let args = ProcessInfo.processInfo.arguments
        let demo = args.contains("--demo")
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
            let menu = StatusMenu(services: services)
            menu.openShelf = { [weak shelf] in shelf?.show() }
            statusMenu = menu

            if !GlobalHotKeys.shared.register(1, .shelf, handler: { [weak shelf] in shelf?.toggle() }) {
                NSLog("Clipport: ⇧⌘V já está em uso por outro app")
            }
            if demo {
                shelf.show()
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.4) { shelf.applyDemo(args) }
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
