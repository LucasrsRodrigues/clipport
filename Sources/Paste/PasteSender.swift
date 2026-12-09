import AppKit
import ApplicationServices
import Carbon.HIToolbox
import ClipCore

/// Coloca um item no pasteboard e manda ⌘V para o app que está na frente.
/// Mandar teclas para outro app exige a permissão de Acessibilidade. Com assinatura ad-hoc o
/// macOS esquece a permissão a cada build; com um certificado local estável ela fica.
@MainActor
public enum PasteSender {
    public static var isTrusted: Bool { AXIsProcessTrusted() }

    /// Abre o pedido do sistema (só aparece se ainda não houver permissão).
    @discardableResult
    public static func requestTrust() -> Bool {
        AXIsProcessTrustedWithOptions(["AXTrustedCheckOptionPrompt": true] as CFDictionary)
    }

    /// Escreve no pasteboard marcando a cópia como do Clipport (o watcher não a guarda de novo).
    public static func write(to pb: NSPasteboard = .general, _ fill: (NSPasteboard) -> Void) {
        pb.clearContents()
        fill(pb)
        pb.setData(Data(), forType: NSPasteboard.PasteboardType(PrivacyFilter.ownType))
    }

    /// Texto. `plain` = só texto simples, sem RTF/HTML (⇧↩ no Figma).
    public static func write(string: String, rtf: Data? = nil, plain: Bool = false, to pb: NSPasteboard = .general) {
        write(to: pb) { pb in
            pb.setString(string, forType: .string)
            if !plain, let rtf { pb.setData(rtf, forType: .rtf) }
        }
    }

    /// Hora do último ⌘V enviado pelo próprio Clipport (a Pilha não conta esse como colado pela pessoa).
    public private(set) static var lastSyntheticPaste: Date = .distantPast

    /// Manda ⌘V. Devolve false sem a permissão (o chamador mostra o aviso do Figma).
    @discardableResult
    public static func sendCommandV() -> Bool {
        guard isTrusted else { return false }
        lastSyntheticPaste = Date()
        let source = CGEventSource(stateID: .combinedSessionState)
        let key = CGKeyCode(kVK_ANSI_V)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) else { return false }
        down.flags = .maskCommand
        up.flags = .maskCommand
        down.post(tap: .cghidEventTap)
        up.post(tap: .cghidEventTap)
        return true
    }

    /// Fluxo completo: escreve, devolve o foco ao app de antes e cola.
    public static func paste(string: String, plain: Bool = false, into app: NSRunningApplication?) async -> Bool {
        write(string: string, plain: plain)
        return await pasteCurrent(into: app)
    }

    /// Cola o que já está no pasteboard no app indicado (nil = o que estiver na frente).
    public static func pasteCurrent(into app: NSRunningApplication?) async -> Bool {
        if let app, app != NSRunningApplication.current {
            app.activate()
            // O app precisa estar de fato na frente antes do ⌘V.
            for _ in 0..<20 where NSWorkspace.shared.frontmostApplication != app {
                try? await Task.sleep(for: .milliseconds(15))
            }
        }
        try? await Task.sleep(for: .milliseconds(40))
        return sendCommandV()
    }
}
