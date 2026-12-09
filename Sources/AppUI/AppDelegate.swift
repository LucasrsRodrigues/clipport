import AppKit
import Store

/// Liga tudo ao abrir. O app vive na barra de menus (LSUIElement), sem ícone no Dock.
@MainActor
public final class AppDelegate: NSObject, NSApplicationDelegate {
    private var services: AppServices?
    private var statusMenu: StatusMenu?

    public override init() { super.init() }

    public func applicationDidFinishLaunching(_ notification: Notification) {
        do {
            let services = AppServices(store: try ClipStore())
            services.start()
            self.services = services
            statusMenu = StatusMenu(services: services)
        } catch {
            let alert = NSAlert()
            alert.messageText = "O Clipport não conseguiu abrir o histórico"
            alert.informativeText = error.localizedDescription
            alert.runModal()
            NSApp.terminate(nil)
        }
    }
}
