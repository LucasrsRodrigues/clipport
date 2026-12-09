import AppKit

/// Vigia o pasteboard geral. O macOS não avisa quando ele muda, então a única forma é olhar o
/// `changeCount`: é um inteiro lido em memória, barato. O timer tem tolerância grande para o
/// sistema juntar os disparos com outros (menos acordadas da CPU, melhor para a bateria).
@MainActor
public final class PasteboardWatcher {
    public struct Capture: Sendable {
        public let snapshot: PasteboardSnapshot
        public let kind: ClipKind
        public let hash: String
        public let date: Date

        public init(snapshot: PasteboardSnapshot, kind: ClipKind, hash: String, date: Date) {
            self.snapshot = snapshot
            self.kind = kind
            self.hash = hash
            self.date = date
        }
    }

    public enum Event: Sendable {
        case captured(Capture)
        case skipped(PrivacyFilter.Reason, changeCount: Int)
    }

    public var filter: PrivacyFilter
    public var isPaused = false
    public private(set) var isRunning = false

    private let pasteboard: NSPasteboard
    private let interval: TimeInterval
    private let onEvent: @MainActor (Event) -> Void
    private var timer: Timer?
    private var lastChangeCount: Int
    private var lastHash: String?

    public init(pasteboard: NSPasteboard = .general, interval: TimeInterval = 0.5,
                filter: PrivacyFilter = PrivacyFilter(), onEvent: @escaping @MainActor (Event) -> Void) {
        self.pasteboard = pasteboard
        self.interval = interval
        self.filter = filter
        self.onEvent = onEvent
        self.lastChangeCount = pasteboard.changeCount
    }

    public func start() {
        guard timer == nil else { return }
        lastChangeCount = pasteboard.changeCount   // o que já estava copiado antes de abrir não entra
        let t = Timer(timeInterval: interval, repeats: true) { _ in
            MainActor.assumeIsolated { self.tick() }
        }
        t.tolerance = interval * 0.5
        RunLoop.main.add(t, forMode: .common)
        timer = t
        isRunning = true
    }

    public func stop() {
        timer?.invalidate()
        timer = nil
        isRunning = false
    }

    /// Uma olhada. Público para os testes e para "verificar agora" ao abrir a prateleira.
    public func tick() {
        let count = pasteboard.changeCount
        guard count != lastChangeCount else { return }
        lastChangeCount = count
        if isPaused { onEvent(.skipped(.paused, changeCount: count)); return }

        let snap = PasteboardReader.snapshot(of: pasteboard, changeCount: count)
        if case .skip(let reason) = filter.evaluate(snap) {
            onEvent(.skipped(reason, changeCount: count))
            return
        }
        guard let kind = Classifier.kind(of: snap) else {
            onEvent(.skipped(.empty, changeCount: count))
            return
        }
        let hash = Classifier.contentHash(of: snap, kind: kind)
        if hash == lastHash { onEvent(.skipped(.duplicate, changeCount: count)); return }
        lastHash = hash
        onEvent(.captured(Capture(snapshot: snap, kind: kind, hash: hash, date: Date())))
    }
}

/// Lê o pasteboard do AppKit para um `PasteboardSnapshot`.
@MainActor
public enum PasteboardReader {
    public static func snapshot(of pb: NSPasteboard, changeCount: Int) -> PasteboardSnapshot {
        let types = (pb.types ?? []).map(\.rawValue)
        let front = NSWorkspace.shared.frontmostApplication
        var snap = PasteboardSnapshot(changeCount: changeCount, types: types,
                                      sourceBundleID: front?.bundleIdentifier,
                                      sourceAppName: front?.localizedName)
        // Itens confidenciais nem são lidos: decidir só pelos tipos já basta.
        let filterOnly: Set<String> = [PrivacyFilter.concealedType, PrivacyFilter.ownType]
        if !filterOnly.isDisjoint(with: types) { return snap }

        if let urls = pb.readObjects(forClasses: [NSURL.self], options: [.urlReadingFileURLsOnly: true]) as? [URL],
           !urls.isEmpty {
            snap.fileURLs = urls
        }
        if snap.fileURLs.isEmpty {
            snap.imageData = pb.data(forType: .png) ?? pb.data(forType: .tiff)
        }
        snap.string = pb.string(forType: .string)
        return snap
    }
}
