import AppKit
import ClipCore
import Observation
import Paste
import Store

/// Estado do app: vigia a área de transferência, guarda no Store e cola itens.
@MainActor @Observable
public final class AppServices {
    public enum PauseOption: CaseIterable {
        case fifteenMinutes, oneHour, untilTomorrow, untilResumed

        public var title: String {
            switch self {
            case .fifteenMinutes: "Por 15 minutos"
            case .oneHour: "Por 1 hora"
            case .untilTomorrow: "Até amanhã"
            case .untilResumed: "Até eu retomar"
            }
        }

        /// Quando a captura volta sozinha (nil = só manualmente). "Até amanhã" = 9h do dia seguinte.
        func resumeDate(from now: Date, calendar: Calendar = .current) -> Date? {
            switch self {
            case .fifteenMinutes: now.addingTimeInterval(15 * 60)
            case .oneHour: now.addingTimeInterval(60 * 60)
            case .untilTomorrow:
                calendar.date(bySettingHour: 9, minute: 0, second: 0,
                              of: calendar.date(byAdding: .day, value: 1, to: now)!)
            case .untilResumed: nil
            }
        }
    }

    public let store: ClipStore
    public private(set) var isPaused = false
    public private(set) var pausedUntil: Date?
    /// "Ignorar a próxima cópia": a próxima mudança no pasteboard não entra.
    public var ignoreNext = false
    public private(set) var itemCount = 0
    public private(set) var lastError: String?

    /// Chamado a cada item guardado (pulso do ícone).
    public var onCapture: (() -> Void)?
    /// Algo não foi guardado (toast da tela 09d). Nunca leva o conteúdo, só o motivo e o app.
    @ObservationIgnored public var onSkipped: ((SkipNotice) -> Void)?
    /// Item que acabou de entrar (a Pilha aberta o põe no fim).
    @ObservationIgnored public var onCapturedItem: ((ClipItem) -> Void)?
    /// Avisa que a lista mudou (item novo ou item que subiu para o topo).
    public static let didChange = Notification.Name("app.clipport.didChange")

    @ObservationIgnored private var watcher: PasteboardWatcher!
    @ObservationIgnored private var resumeTimer: Timer?
    @ObservationIgnored private var retentionTimer: Timer?

    public static let retentionKey = "retention"
    /// Quanto tempo o histórico fica guardado (padrão 1 mês). Itens em pinboard não expiram.
    public var retention: Retention {
        get {
            access(keyPath: \.retention)
            return Retention(rawValue: UserDefaults.standard.string(forKey: Self.retentionKey) ?? "") ?? .month
        }
        set {
            withMutation(keyPath: \.retention) {
                UserDefaults.standard.set(newValue.rawValue, forKey: Self.retentionKey)
            }
            applyRetention()
        }
    }

    public enum SkipNotice: Equatable {
        case concealed(app: String?)
        case ignoredApp(String?)
        case tooLarge(kind: String)

        public var text: String {
            switch self {
            case .concealed(let app): "Não guardado: conteúdo confidencial" + (app.map { " (\($0))" } ?? "")
            case .ignoredApp(let app): "Não guardado: \(app ?? "app") está na lista de ignorados"
            case .tooLarge(let kind):
                "\(kind) acima de \(UserDefaults.standard.integer(forKey: Prefs.maxItemMB)) MB não guardad\(kind == "Imagem" ? "a" : "o")"
            }
        }

        public var symbol: String {
            switch self {
            case .concealed: "shield"
            case .ignoredApp: "eye.slash"
            case .tooLarge: "externaldrive.badge.xmark"
            }
        }
    }

    public init(store: ClipStore) {
        self.store = store
        Prefs.register()
        watcher = PasteboardWatcher { [weak self] e in self?.handle(e) }
        applyPrefs()
        NotificationCenter.default.addObserver(forName: UserDefaults.didChangeNotification, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated { self?.applyPrefs() }
        }
    }

    /// Ajustes que mudam o comportamento da captura (salvos na hora).
    func applyPrefs() {
        let filter = Prefs.filter
        if watcher.filter != filter { watcher.filter = filter }
        store.maxItemBytes = Prefs.maxItemBytes
    }

    public func start() {
        applyRetention()
        refreshCount()
        watcher.start()
        retentionTimer = Timer.scheduledTimer(withTimeInterval: 3600, repeats: true) { _ in
            MainActor.assumeIsolated { [weak self] in self?.applyRetention() }
        }
        retentionTimer?.tolerance = 600
    }

    private func handle(_ e: PasteboardWatcher.Event) {
        let app = NSWorkspace.shared.frontmostApplication?.localizedName
        switch e {
        case .skipped(.concealed, _): onSkipped?(.concealed(app: app)); return
        case .skipped(.ignoredApp, _): onSkipped?(.ignoredApp(app)); return
        case .skipped: return
        case .captured: break
        }
        guard case .captured(let c) = e else { return }
        if ignoreNext {
            ignoreNext = false
            return
        }
        do {
            if try store.add(c) == .tooLarge {
                onSkipped?(.tooLarge(kind: c.kind == .image ? "Imagem" : c.kind == .file ? "Arquivo" : "Item"))
                return
            }
            if Prefs.playSound { NSSound(named: "Tink")?.play() }
            refreshCount()
            onCapture?()
            if let item = try? store.item(withHash: c.hash) { onCapturedItem?(item) }
            NotificationCenter.default.post(name: Self.didChange, object: nil)
        } catch {
            lastError = "Não deu para guardar o item: \(error.localizedDescription)"
        }
    }

    // MARK: - Pausa

    public func pause(_ option: PauseOption, now: Date = Date()) {
        isPaused = true
        watcher.isPaused = true
        pausedUntil = option.resumeDate(from: now)
        resumeTimer?.invalidate()
        if let until = pausedUntil {
            let t = Timer(fire: until, interval: 0, repeats: false) { _ in
                MainActor.assumeIsolated { [weak self] in self?.resume() }
            }
            RunLoop.main.add(t, forMode: .common)
            resumeTimer = t
        }
    }

    public func resume() {
        isPaused = false
        watcher.isPaused = false
        pausedUntil = nil
        resumeTimer?.invalidate()
        resumeTimer = nil
    }

    // MARK: - Itens

    public func recent(limit: Int = 5) -> [ClipItem] {
        (try? store.recent(limit: limit)) ?? []
    }

    /// "Apagar histórico…" (fixados ficam).
    public func eraseHistory() {
        _ = try? store.eraseHistory()
        refreshCount()
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    func refreshCount() {
        itemCount = (try? store.count()) ?? 0
    }

    func applyRetention() {
        if (try? store.applyRetention(retention)) ?? 0 > 0 {
            refreshCount()
            NotificationCenter.default.post(name: Self.didChange, object: nil)
        }
    }

    /// Põe o item no pasteboard e o leva para o topo ("mover para o topo", padrão ligado).
    public func copy(_ item: ClipItem, plain: Bool = false) {
        write(item, plain: plain)
        if Prefs.moveItemToTop { try? store.touch(item) }
        NotificationCenter.default.post(name: Self.didChange, object: nil)
    }

    /// Texto avulso (ex.: "Copiar como rgb()"), marcado como do Clipport.
    public func copyText(_ text: String) {
        PasteSender.write(string: text)
    }

    /// Copia e cola no app da frente. Sem a permissão de Acessibilidade, o item fica copiado
    /// (a pessoa cola com ⌘V) e o sistema mostra o pedido de permissão uma vez.
    @discardableResult
    public func paste(_ item: ClipItem, plain: Bool = false) async -> Bool {
        copy(item, plain: plain)
        // Ajustes → "Colar itens no: Área de transferência": só copia.
        guard Prefs.pasteIntoApp else { return false }
        guard PasteSender.isTrusted else {
            requestTrustOnce()
            return false
        }
        return await PasteSender.pasteCurrent(into: nil)
    }

    @ObservationIgnored private var askedTrust = false
    public func requestTrustOnce() {
        guard !askedTrust else { return }
        askedTrust = true
        PasteSender.requestTrust()
    }

    func write(_ item: ClipItem, plain: Bool) {
        switch item.kindRaw {
        case "image":
            guard let url = store.blobURL(for: item), let data = try? Data(contentsOf: url) else { return }
            PasteSender.write { pb in
                pb.setData(data, forType: url.pathExtension == "png" ? .png : .tiff)
            }
        case "file":
            let urls = item.filePaths.map { URL(fileURLWithPath: $0) as NSURL }
            PasteSender.write { pb in pb.writeObjects(urls) }
        default:
            PasteSender.write(string: item.text, plain: plain)
        }
    }
}
