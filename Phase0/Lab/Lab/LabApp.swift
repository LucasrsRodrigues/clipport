import AppKit
import ClipCore
import Paste
import SwiftUI

// Clipport Lab: janela de prova da Onda 0.
//  • lista o que o watcher guarda ou ignora (copie no Keyport para ver "ignorado: concealed");
//  • "Colar em 3 s": troque para outro app (TextEdit, Notas) e o Lab cola um texto lá com ⌘V.
// Registro em ~/Library/Logs/Clipport-Lab.log.

@main
struct LabApp: App {
    @State private var model = LabModel()
    var body: some Scene {
        WindowGroup("Clipport Lab") {
            LabView(model: model).frame(minWidth: 520, minHeight: 420)
        }
    }
}

@MainActor @Observable
final class LabModel {
    struct Row: Identifiable { let id = UUID(); let date = Date(); let text: String; let kept: Bool }
    var rows: [Row] = []
    var trusted = PasteSender.isTrusted
    var status = ""
    private var watcher: PasteboardWatcher?
    private var poll: Timer?

    init() {
        let w = PasteboardWatcher { [weak self] e in self?.record(e) }
        w.start()
        watcher = w
        // A permissão pode chegar com o app aberto.
        poll = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            MainActor.assumeIsolated { [weak self] in self?.trusted = PasteSender.isTrusted }
        }
        log("Lab aberto · Acessibilidade: \(PasteSender.isTrusted ? "sim" : "não")")
    }

    func record(_ e: PasteboardWatcher.Event) {
        let row: Row
        switch e {
        case .captured(let c):
            let preview = (c.snapshot.string ?? c.snapshot.fileURLs.first?.lastPathComponent ?? "imagem")
                .replacingOccurrences(of: "\n", with: " ").prefix(60)
            row = Row(text: "\(c.kind.rawValue) · \(c.snapshot.sourceAppName ?? "?") · \(preview)", kept: true)
            log("guardado \(c.kind.rawValue) app=\(c.snapshot.sourceBundleID ?? "?")")
        case .skipped(let r, _):
            row = Row(text: "ignorado: \(r.rawValue)", kept: false)
            log("ignorado \(r.rawValue)")
        }
        rows.insert(row, at: 0)
    }

    func pasteSoon() {
        status = "Troque para outro app… colando em 3 s"
        Task {
            try? await Task.sleep(for: .seconds(3))
            let target = NSWorkspace.shared.frontmostApplication
            let text = "Colado pelo Clipport Lab às \(Date().formatted(date: .omitted, time: .standard))"
            let ok = await PasteSender.paste(string: text, into: target)
            status = ok ? "⌘V enviado para \(target?.localizedName ?? "?")" : "Sem permissão de Acessibilidade"
            log("colar → \(target?.bundleIdentifier ?? "?") ok=\(ok)")
        }
    }

    /// Prova sem depender de trocar de app a tempo: abre um .txt no TextEdit e cola lá.
    func pasteIntoTextEdit() {
        status = "Abrindo o TextEdit…"
        Task {
            let file = FileManager.default.temporaryDirectory.appendingPathComponent("Clipport Lab — teste.txt")
            try? Data("Teste do Clipport Lab:\n".utf8).write(to: file)
            guard let te = NSWorkspace.shared.urlForApplication(withBundleIdentifier: "com.apple.TextEdit") else {
                status = "TextEdit não encontrado"; return
            }
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = true
            guard let app = try? await NSWorkspace.shared.open([file], withApplicationAt: te, configuration: cfg) else {
                status = "Não abriu o TextEdit"; return
            }
            // Espera o TextEdit estar na frente com a janela pronta.
            for _ in 0..<100 where NSWorkspace.shared.frontmostApplication?.bundleIdentifier != "com.apple.TextEdit" {
                try? await Task.sleep(for: .milliseconds(50))
            }
            try? await Task.sleep(for: .milliseconds(600))
            let front = NSWorkspace.shared.frontmostApplication
            // Cursor no fim do texto (⌘↓) antes de colar.
            if let src = CGEventSource(stateID: .combinedSessionState),
               let d = CGEvent(keyboardEventSource: src, virtualKey: 125, keyDown: true),
               let u = CGEvent(keyboardEventSource: src, virtualKey: 125, keyDown: false) {
                d.flags = .maskCommand; u.flags = .maskCommand
                d.post(tap: .cghidEventTap); u.post(tap: .cghidEventTap)
            }
            let text = "Colado pelo Clipport Lab às \(Date().formatted(date: .omitted, time: .standard))"
            let ok = await PasteSender.paste(string: text, into: app)
            status = ok ? "⌘V enviado para \(front?.localizedName ?? "?") — confira a janela do TextEdit" : "Sem permissão de Acessibilidade"
            log("colar-textedit → \(front?.bundleIdentifier ?? "?") ok=\(ok)")
        }
    }

    func log(_ s: String) {
        let url = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/Clipport-Lab.log")
        let line = "\(Date().ISO8601Format()) \(s)\n"
        if let h = try? FileHandle(forWritingTo: url) {
            h.seekToEndOfFile(); h.write(Data(line.utf8)); try? h.close()
        } else {
            try? Data(line.utf8).write(to: url)
        }
    }
}

struct LabView: View {
    let model: LabModel
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Label(model.trusted ? "Acessibilidade: permitida" : "Acessibilidade: não permitida",
                      systemImage: model.trusted ? "checkmark.seal.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(model.trusted ? .green : .orange)
                Spacer()
                if !model.trusted { Button("Pedir permissão") { PasteSender.requestTrust() } }
                Button("Colar em 3 s") { model.pasteSoon() }
                Button("Colar no TextEdit") { model.pasteIntoTextEdit() }.keyboardShortcut(.defaultAction)
            }
            if !model.status.isEmpty { Text(model.status).font(.callout).foregroundStyle(.secondary) }
            Text("Copie coisas em outros apps. Uma cópia do Keyport deve aparecer como “ignorado: concealed”.")
                .font(.callout).foregroundStyle(.secondary)
            List(model.rows) { r in
                HStack {
                    Image(systemName: r.kept ? "tray.and.arrow.down" : "eye.slash").foregroundStyle(r.kept ? .blue : .secondary)
                    Text(r.text).lineLimit(1)
                    Spacer()
                    Text(r.date.formatted(date: .omitted, time: .standard)).foregroundStyle(.secondary).monospacedDigit()
                }
            }
        }
        .padding(16)
    }
}
