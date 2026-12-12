import AppKit
import ClipCore
import DesignSystem
import ServiceManagement
import Store
import SwiftUI
import UniformTypeIdentifiers

/// Janela de Ajustes (Figma 07): 680 pt de largura, altura pelo conteúdo, abas na barra de cima.
@MainActor
public final class SettingsWindowController {
    private let services: AppServices
    private var window: NSWindow?

    public init(services: AppServices) {
        self.services = services
    }

    public func show(tab: SettingsView.Tab = .general) {
        if window == nil {
            let host = NSHostingController(rootView: SettingsView(services: services, tab: tab))
            host.sizingOptions = .preferredContentSize
            let w = NSWindow(contentViewController: host)
            w.styleMask = [.titled, .closable, .fullSizeContentView]
            w.titlebarAppearsTransparent = true
            w.titleVisibility = .hidden
            w.isReleasedWhenClosed = false
            w.center()
            window = w
        }
        NSApp.activate()
        window?.makeKeyAndOrderFront(nil)
    }
}

public struct SettingsView: View {
    public enum Tab: String, CaseIterable {
        case general, shortcuts, privacy, advanced

        var title: String {
            switch self {
            case .general: "Geral"
            case .shortcuts: "Atalhos"
            case .privacy: "Privacidade"
            case .advanced: "Avançado"
            }
        }

        /// Altura do conteúdo por aba (a janela anima a troca, 200 ms).
        var height: CGFloat {
            switch self {
            case .general: 730
            case .shortcuts: 650
            case .privacy: 600
            case .advanced: 230
            }
        }

        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .shortcuts: "keyboard"
            case .privacy: "hand.raised"
            case .advanced: "slider.horizontal.3"
            }
        }
    }

    let services: AppServices
    @State var tab: Tab

    public var body: some View {
        VStack(spacing: 0) {
            toolbar
            Divider()
            Group {
                switch tab {
                case .general: GeneralSettings(services: services)
                case .shortcuts: ShortcutSettings()
                case .privacy: PrivacySettings(services: services)
                case .advanced: AdvancedSettings()
                }
            }
            .formStyle(.grouped)
            .frame(height: tab.height)
        }
        .frame(width: 680)
        .tint(Color.cp.accent)
        .animation(.easeInOut(duration: 0.2), value: tab)
    }

    /// Título da aba + ícones (como as preferências do sistema).
    private var toolbar: some View {
        VStack(spacing: 6) {
            Text(tab.title).font(.system(size: 13, weight: .semibold))
            HStack(spacing: 4) {
                ForEach(Tab.allCases, id: \.self) { t in
                    Button { tab = t } label: {
                        VStack(spacing: 3) {
                            Image(systemName: t.symbol).font(.system(size: 17))
                            Text(t.title).font(.system(size: 10))
                        }
                        .foregroundStyle(tab == t ? Color.cp.accent : Color.cp.labelSecondary)
                        .frame(width: 70, height: 46)
                        .background(tab == t ? Color.cp.bgControl : .clear, in: RoundedRectangle(cornerRadius: 7))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(.top, 8)
        .padding(.bottom, 8)
        .frame(maxWidth: .infinity)
        .background(Color.cp.bgSidebar)
    }
}

// MARK: - Geral (07a)

struct GeneralSettings: View {
    let services: AppServices
    @State private var launchAtLogin = SMAppService.mainApp.status == .enabled
    @AppStorage(Prefs.showMenuBarIcon) private var showIcon = true
    @AppStorage(Prefs.shelfScreen) private var shelfScreen = "cursor"
    @AppStorage(Prefs.pasteMode) private var pasteMode = "app"
    @AppStorage(Prefs.moveToTop) private var moveToTop = true
    @AppStorage(Prefs.quickPasteModifier) private var quickMod = "command"
    @AppStorage(Prefs.soundOnCopy) private var sound = false
    @AppStorage(Prefs.maxItemMB) private var maxMB = 50
    @State private var pendingRetention: Retention?
    @State private var expiring = 0
    @State private var confirmErase = false
    @State private var usage = ""

    var body: some View {
        Form {
            Section("Início") {
                Toggle("Abrir ao iniciar sessão", isOn: $launchAtLogin)
                    .onChange(of: launchAtLogin) { _, on in
                        do { on ? try SMAppService.mainApp.register() : try SMAppService.mainApp.unregister() }
                        catch { launchAtLogin = SMAppService.mainApp.status == .enabled }
                    }
                Toggle(isOn: $showIcon) {
                    Text("Mostrar ícone na barra de menu")
                    Text("Sem o ícone, o Clipport abre só pelo atalho.")
                }
                Picker("Abrir a prateleira na", selection: $shelfScreen) {
                    Text("Tela com o cursor").tag("cursor")
                    Text("Tela principal").tag("main")
                }
            }
            Section("Colar") {
                Picker(selection: $pasteMode) {
                    Text("App ativo").tag("app")
                    Text("Área de transferência").tag("clipboard")
                } label: {
                    Text("Colar itens no")
                    Text("App ativo manda ⌘V para o app da frente (precisa de Acessibilidade).")
                }
                .pickerStyle(.segmented)
                Toggle("Ao colar, mover o item para o topo", isOn: $moveToTop)
                Picker(selection: $quickMod) {
                    Text("⌘ Command").tag("command")
                    Text("⌥ Option").tag("option")
                    Text("⌃ Control").tag("control")
                } label: {
                    Text("Colar rápido com")
                    Text("1–9 cola; com ⇧ junto, em texto simples.")
                }
                Toggle("Som ao copiar", isOn: $sound)
            }
            Section("Histórico") {
                Picker(selection: Binding(get: { services.retention }, set: askRetention)) {
                    ForEach(Retention.allCases, id: \.self) { Text($0.title).tag($0) }
                } label: {
                    Text("Guardar histórico")
                    Text("Itens mais antigos são apagados. Pinboards e fixados nunca.")
                }
                Picker(selection: $maxMB) {
                    ForEach([10, 25, 50, 100, 250], id: \.self) { Text("\($0) MB").tag($0) }
                    Text("Sem limite").tag(0)
                } label: {
                    Text("Ignorar itens maiores que")
                    Text("Imagens e arquivos acima disso não entram.")
                }
                LabeledContent {
                    Button("Mostrar no Finder") {
                        if let dir = services.store.directory { NSWorkspace.shared.activateFileViewerSelecting([dir]) }
                    }
                } label: {
                    Text("\(services.itemCount.formatted()) \(services.itemCount == 1 ? "item" : "itens") · \(usage)")
                    Text("~/Library/Application Support/Clipport")
                }
                LabeledContent {
                    Button("Apagar…", role: .destructive) { confirmErase = true }
                        .foregroundStyle(Color.cp.statusDanger)
                } label: {
                    Text("Apagar histórico…")
                    Text("Fixados e pinboards ficam. Não dá para desfazer.")
                }
            }
        }
        .onAppear { refreshUsage() }
        .alert("Apagar \(expiring) itens mais antigos?", isPresented: Binding(
            get: { pendingRetention != nil }, set: { if !$0 { pendingRetention = nil } })) {
            Button("Cancelar", role: .cancel) { pendingRetention = nil }
            Button("Apagar", role: .destructive) {
                if let r = pendingRetention { services.retention = r }
                pendingRetention = nil
                refreshUsage()
            }
        } message: {
            Text("Com o prazo novo, eles saem do histórico agora. Fixados ficam.")
        }
        .alert("Apagar todo o histórico?", isPresented: $confirmErase) {
            Button("Cancelar", role: .cancel) {}
            Button("Apagar histórico", role: .destructive) {
                services.eraseHistory()
                refreshUsage()
            }
        } message: {
            Text("Itens fixados e pinboards ficam. Não dá para desfazer.")
        }
    }

    /// Diminuir o prazo pergunta antes de apagar.
    private func askRetention(_ r: Retention) {
        let n = (try? services.store.countExpiring(r)) ?? 0
        if n > 0 {
            expiring = n
            pendingRetention = r
        } else {
            services.retention = r
        }
    }

    private func refreshUsage() {
        usage = ByteCountFormatter.string(fromByteCount: services.store.diskUsage(), countStyle: .file)
    }
}

// MARK: - Atalhos (07c)

struct ShortcutSettings: View {
    @State private var tick = 0

    var body: some View {
        Form {
            Section("Globais (em qualquer app)") {
                ForEach(Shortcut.allCases, id: \.self) { s in
                    LabeledContent(s.title) { ShortcutField(shortcut: s, tick: $tick) }
                }
            }
            Section("Na prateleira") {
                fixed("Próximo pinboard", "⌘→")
                fixed("Pinboard anterior", "⌘←")
                fixed("Pausar / retomar captura", "⌘T")
            }
            Section {
                fixed("Colar · texto simples", "↩  ⇧↩")
                fixed("Pré-visualizar · Editar · Renomear", "Espaço  ⌘E  ⌘R")
                fixed("Novo pinboard · Adicionar à Pilha", "⇧⌘N  ⇧⌘C")
                fixed("Buscar · Ir para o item", "⌘F  ⌘G")
            } header: {
                Text("Fixos")
            } footer: {
                Text("Clique num atalho e digite a nova combinação. ⌫ limpa. Conflito com outro app aparece em amarelo.")
                    .font(.system(size: 11)).foregroundStyle(.secondary)
            }
        }
    }

    private func fixed(_ title: String, _ keys: String) -> some View {
        LabeledContent(title) {
            HStack(spacing: 6) {
                Text(keys).font(.system(size: 12, weight: .medium)).foregroundStyle(.secondary)
                Image(systemName: "lock").font(.system(size: 10)).foregroundStyle(.tertiary)
            }
            .padding(EdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 8))
            .frame(minWidth: 120, alignment: .trailing)
            .background(Color.cp.bgControl, in: RoundedRectangle(cornerRadius: 6))
        }
    }
}

/// Gravador de atalho (Figma: Shortcut Field).
struct ShortcutField: View {
    let shortcut: Shortcut
    @Binding var tick: Int
    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        let _ = tick
        let combo = shortcut.combo
        let conflict = combo.map { GlobalHotKeys.shared.conflicts.contains($0) } ?? false
        HStack(spacing: 6) {
            Button { recording ? stop() : start() } label: {
                Text(recording ? "Digite…" : combo == nil ? "Nenhum" : shortcut.label)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(recording ? Color.cp.accent : combo == nil ? .secondary : .primary)
                    .frame(width: 110, alignment: .leading)
                    .padding(EdgeInsets(top: 3, leading: 8, bottom: 3, trailing: 8))
                    .background(conflict ? Color.cp.statusWarning.opacity(0.2) : Color.cp.bgControl,
                                in: RoundedRectangle(cornerRadius: 6))
                    .overlay {
                        RoundedRectangle(cornerRadius: 6)
                            .strokeBorder(recording ? Color.cp.focusRing : conflict ? Color.cp.statusWarning : .clear, lineWidth: 1.5)
                    }
            }
            .buttonStyle(.plain)
            .help(conflict ? "Outro app já usa esta combinação" : "Clique e digite a combinação")
            Button {
                shortcut.save(nil, label: "")
                bump()
            } label: {
                Image(systemName: "xmark").font(.system(size: 9, weight: .bold)).foregroundStyle(.secondary)
            }
            .buttonStyle(.plain)
            .help("Desligar este atalho")
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { e in
            let code = e.keyCode
            let combo = GlobalHotKeys.Combo.from(e)
            let name = Shortcut.keyName(e)
            MainActor.assumeIsolated {
                if code == 53 { stop(); return }                 // esc cancela
                if code == 51 {                                  // ⌫ limpa
                    shortcut.save(nil, label: "")
                    stop(); bump(); return
                }
                guard let combo else { return }
                shortcut.save(combo, label: combo.display(key: name))
                stop(); bump()
            }
            return nil
        }
    }

    private func stop() {
        recording = false
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
    }

    /// Redesenha depois que o app registrou de novo (para mostrar conflito).
    private func bump() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { tick += 1 }
    }
}

// MARK: - Privacidade (07b)

struct PrivacySettings: View {
    let services: AppServices
    @AppStorage(Prefs.ignoreConcealed) private var concealed = true
    @AppStorage(Prefs.ignoreTransient) private var transient = true
    @State private var apps: [String] = UserDefaults.standard.stringArray(forKey: Prefs.ignoredApps) ?? []
    @State private var selected: String?

    var body: some View {
        Form {
            Section("O que não entra") {
                Toggle(isOn: $concealed) {
                    Text("Ignorar conteúdo confidencial")
                    Text("Senhas e códigos marcados como confidenciais (Keyport, 1Password, Senhas) nunca são guardados.")
                }
                Toggle(isOn: $transient) {
                    Text("Ignorar conteúdo transitório")
                    Text("Cópias que o app de origem marca como temporárias.")
                }
            }
            Section {
                List(selection: $selected) {
                    ForEach(apps, id: \.self) { id in
                        IgnoredAppRow(bundleID: id).tag(id)
                    }
                }
                .frame(height: min(CGFloat(max(apps.count, 1)) * 40, 200))
                HStack(spacing: 12) {
                    Button { addApp() } label: { Image(systemName: "plus") }
                    Button {
                        guard let selected else { return }
                        apps.removeAll { $0 == selected }
                        self.selected = nil
                        save()
                    } label: { Image(systemName: "minus") }
                        .disabled(selected == nil)
                }
                .buttonStyle(.borderless)
            } header: {
                Text("Apps ignorados")
            }
            Section("Captura") {
                Picker(selection: Binding(get: { pauseTag }, set: setPause)) {
                    Text("Não pausado").tag("none")
                    ForEach(Array(AppServices.PauseOption.allCases.enumerated()), id: \.offset) { i, o in
                        Text(o.title).tag("p\(i)")
                    }
                } label: {
                    Text("Pausar captura")
                    Text("Nada copiado durante a pausa é guardado. Também com ⌘T e na barra de menu.")
                }
            }
        }
    }

    private var pauseTag: String { services.isPaused ? "p3" : "none" }

    private func setPause(_ tag: String) {
        if tag == "none" { services.resume(); return }
        if let i = Int(tag.dropFirst()) { services.pause(AppServices.PauseOption.allCases[i]) }
    }

    private func save() {
        UserDefaults.standard.set(apps, forKey: Prefs.ignoredApps)
    }

    /// Seletor de apps; guarda o bundle id (não o nome traduzido).
    private func addApp() {
        let panel = NSOpenPanel()
        panel.directoryURL = URL(fileURLWithPath: "/Applications")
        panel.allowedContentTypes = [.application]
        panel.allowsMultipleSelection = true
        panel.prompt = "Ignorar"
        guard panel.runModal() == .OK else { return }
        for url in panel.urls {
            if let id = Bundle(url: url)?.bundleIdentifier, !apps.contains(id) { apps.append(id) }
        }
        save()
    }
}

struct IgnoredAppRow: View {
    let bundleID: String
    /// Nome dos apps da lista de fábrica, mesmo quando não estão instalados.
    static let knownNames = [
        "app.keyport.mac": "Keyport", "com.1password.1password": "1Password",
        "com.agilebits.onepassword7": "1Password 7", "com.bitwarden.desktop": "Bitwarden",
        "com.apple.keychainaccess": "Acesso às Chaves", "com.apple.Passwords": "Senhas",
    ]
    var body: some View {
        let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID)
        HStack(spacing: 10) {
            if let url {
                Image(nsImage: NSWorkspace.shared.icon(forFile: url.path)).resizable().frame(width: 24, height: 24)
            } else {
                Image(systemName: "app.dashed").font(.system(size: 18)).foregroundStyle(.secondary).frame(width: 24, height: 24)
            }
            VStack(alignment: .leading, spacing: 1) {
                Text(url.map { FileManager.default.displayName(atPath: $0.path).replacingOccurrences(of: ".app", with: "") }
                     ?? Self.knownNames[bundleID] ?? bundleID)
                    .font(.system(size: 13))
                Text(bundleID).font(.system(size: 10)).foregroundStyle(.secondary)
            }
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Avançado

struct AdvancedSettings: View {
    @AppStorage(Prefs.stackSeparator) private var separator = StackSeparator.newline.rawValue
    @State private var reset = false

    var body: some View {
        Form {
            Section("Pilha") {
                Picker(selection: $separator) {
                    Text("Nova linha").tag(StackSeparator.newline.rawValue)
                    Text("Tab").tag(StackSeparator.tab.rawValue)
                    Text("Nada").tag(StackSeparator.none.rawValue)
                } label: {
                    Text("Colar tudo separa os itens com")
                }
            }
            Section("Boas-vindas") {
                LabeledContent {
                    Button(reset ? "Feito" : "Redefinir") {
                        UserDefaults.standard.set(false, forKey: Prefs.didOnboard)
                        reset = true
                    }
                    .disabled(reset)
                } label: {
                    Text("Mostrar a primeira abertura de novo")
                    Text("Aparece na próxima vez que o Clipport abrir.")
                }
            }
        }
    }
}
