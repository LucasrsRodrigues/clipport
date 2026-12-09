import AppUI
import SwiftUI

// O alvo do app é só isto. Telas, dados e serviços vivem no pacote (Sources/).
@main
struct ClipportApp: App {
    @NSApplicationDelegateAdaptor(AppDelegate.self) private var delegate

    var body: some Scene {
        // Ajustes de verdade chegam na Onda 5; o app vive no ícone da barra (AppDelegate).
        Settings { EmptyView() }
    }
}
