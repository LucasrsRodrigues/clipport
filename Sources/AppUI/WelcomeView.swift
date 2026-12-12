import AppKit
import DesignSystem
import Paste
import Store
import SwiftUI

/// Primeira abertura (Figma 08): atalho, quanto guardar e Acessibilidade. A captura já começou.
@MainActor
public final class WelcomeWindowController {
    private let services: AppServices
    private var window: NSWindow?
    var onStart: (() -> Void)?

    public init(services: AppServices) {
        self.services = services
    }

    public static var shouldShow: Bool { !UserDefaults.standard.bool(forKey: Prefs.didOnboard) }

    public func show() {
        let view = WelcomeView(services: services, onSkip: { [weak self] in self?.finish(open: false) },
                               onStart: { [weak self] in self?.finish(open: true) })
        let host = NSHostingController(rootView: view)
        host.sizingOptions = .preferredContentSize
        let w = NSWindow(contentViewController: host)
        w.styleMask = [.titled, .closable, .fullSizeContentView]
        w.titlebarAppearsTransparent = true
        w.titleVisibility = .hidden
        w.isMovableByWindowBackground = true
        w.isReleasedWhenClosed = false
        w.center()
        w.alphaValue = 0
        window = w
        NSApp.activate()
        w.makeKeyAndOrderFront(nil)
        NSAnimationContext.runAnimationGroup { ctx in
            ctx.duration = 0.2
            w.animator().alphaValue = 1
        }
    }

    private func finish(open: Bool) {
        UserDefaults.standard.set(true, forKey: Prefs.didOnboard)
        window?.close()
        window = nil
        if open { onStart?() }
    }
}

struct WelcomeView: View {
    let services: AppServices
    let onSkip: () -> Void
    let onStart: () -> Void
    @State private var trusted = PasteSender.isTrusted
    @State private var tick = 0
    private let timer = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            Image(nsImage: NSApp.applicationIconImage).resizable().frame(width: 96, height: 96)
                .padding(.top, 28)
            Text("Boas-vindas ao Clipport").font(.system(size: 26, weight: .bold)).padding(.top, 14)
            Text("Tudo o que você copia fica guardado no seu Mac. Três ajustes e pronto.")
                .font(.system(size: 13)).foregroundStyle(Color.cp.labelSecondary).padding(.top, 6)

            VStack(spacing: 10) {
                step(1, "Atalho para abrir", "Abre a prateleira em qualquer app.") {
                    ShortcutField(shortcut: .shelf, tick: $tick)
                }
                step(2, "Quanto guardar", "Pinboards ficam para sempre. Dá para mudar depois.") {
                    Picker("", selection: Binding(get: { services.retention }, set: { services.retention = $0 })) {
                        ForEach(Retention.allCases, id: \.self) { Text($0.title).tag($0) }
                    }
                    .labelsHidden()
                    .fixedSize()
                }
                step(3, "Colar direto no app",
                     "Para mandar ⌘V por você, o macOS pede Acessibilidade. Sem ela, o item só vai para a área de transferência.") {
                    HStack(spacing: 8) {
                        HStack(spacing: 4) {
                            Circle().fill(trusted ? Color.cp.statusSuccess : Color.cp.statusWarning).frame(width: 6, height: 6)
                            Text(trusted ? "Pronto" : "Pendente").font(.system(size: 11, weight: .medium))
                        }
                        .foregroundStyle(trusted ? Color.cp.statusSuccess : Color.cp.statusWarning)
                        .padding(EdgeInsets(top: 2, leading: 7, bottom: 2, trailing: 7))
                        .background((trusted ? Color.cp.statusSuccess : Color.cp.statusWarning).opacity(0.12), in: Capsule())
                        if !trusted {
                            Button("Permitir…") { askTrust() }
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .padding(.top, 22)

            Label("Senhas e códigos marcados como confidenciais (Keyport, 1Password) nunca entram.", systemImage: "checkmark.shield")
                .font(.system(size: 11)).foregroundStyle(Color.cp.labelSecondary)
                .padding(.top, 14)

            HStack {
                Button("Pular", action: onSkip).buttonStyle(.plain).foregroundStyle(Color.cp.labelSecondary)
                Spacer()
                Button("Começar", action: onStart)
                    .buttonStyle(ShelfButtonStyle(filled: true, accent: true))
                    .keyboardShortcut(.defaultAction)
            }
            .font(.system(size: 13, weight: .medium))
            .padding(EdgeInsets(top: 18, leading: 24, bottom: 20, trailing: 24))
        }
        .frame(width: 620)
        .tint(Color.cp.accent)
        // Status da permissão checado a cada 1 s só enquanto a janela está aberta.
        .onReceive(timer) { _ in trusted = PasteSender.isTrusted }
    }

    private func step<C: View>(_ n: Int, _ title: String, _ detail: String, @ViewBuilder trailing: () -> C) -> some View {
        HStack(spacing: 12) {
            Text("\(n)").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.cp.accent)
                .frame(width: 24, height: 24).background(Color.cp.accentSoft, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.system(size: 13, weight: .semibold))
                Text(detail).font(.system(size: 11)).foregroundStyle(Color.cp.labelSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 12)
            trailing()
        }
        .padding(14)
        .background(Color.cp.bgCard, in: RoundedRectangle(cornerRadius: CP.radiusCard - 4, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: CP.radiusCard - 4, style: .continuous)
                .strokeBorder(Color.cp.borderCard, lineWidth: CP.strokeHairline)
        }
    }

    /// Mostra o pedido do sistema e abre Ajustes do Sistema › Privacidade › Acessibilidade.
    private func askTrust() {
        PasteSender.requestTrust()
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }
}
