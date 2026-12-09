import AppKit
import ClipCore
import DesignSystem
import Paste
import Store
import SwiftUI

/// Estado da Pilha (Figma 04): fila, itens recém-colados, texto simples e aviso.
@MainActor @Observable
final class StackModel {
    struct Entry: Identifiable {
        let id = UUID()
        let clip: ClipItem
    }

    struct Pasted: Identifiable {
        let id: UUID
        let label: String
    }

    let services: AppServices
    private(set) var stack = PasteStack<Entry>()
    /// Colados ficam 3 s como “— colado” a 45 % e somem.
    private(set) var pasted: [Pasted] = []
    var plain = false {
        didSet { if plain != oldValue { lastWritten = nil; syncPasteboard() } }
    }
    private(set) var toast: String?
    /// Aberta pelo ⇧⌘C: fecha sozinha quando esvazia. Pela prateleira: mostra o estado vazio.
    var openedByHotkey = false
    var isOpen = false

    @ObservationIgnored var onEmptied: (() -> Void)?
    @ObservationIgnored private var lastWritten: UUID?
    @ObservationIgnored private var toastTask: Task<Void, Never>?

    init(services: AppServices) {
        self.services = services
    }

    var entries: [Entry] { stack.items }
    var count: Int { stack.count }
    var isEmpty: Bool { stack.isEmpty }

    static func label(_ clip: ClipItem) -> String {
        let t = (clip.title ?? clip.text).replacingOccurrences(of: "\n", with: " ").trimmingCharacters(in: .whitespaces)
        return t.isEmpty ? CardInfo.title(clip) : t
    }

    // MARK: - Juntar

    func add(_ clip: ClipItem) {
        withAnimation(Motion.stackAdvance) { stack.append(Entry(clip: clip)) }
        // A cópia nova tomou a área de transferência: põe o próximo de volta.
        lastWritten = nil
        syncPasteboard()
    }

    func remove(_ id: UUID) {
        withAnimation(Motion.stackAdvance) { stack.remove(id: id) }
        lastWritten = nil
        syncPasteboard()
    }

    func move(from source: IndexSet, to destination: Int) {
        stack.move(from: source, to: destination)
        lastWritten = nil
        syncPasteboard()
    }

    func reverse() {
        withAnimation(Motion.reduceMotion ? nil : .spring(response: 0.24, dampingFraction: 0.85)) { stack.reverse() }
        lastWritten = nil
        syncPasteboard()
    }

    func clear() {
        stack.removeAll()
        pasted.removeAll()
        lastWritten = nil
    }

    /// O próximo fica sempre na área de transferência, pronto para o ⌘V.
    func syncPasteboard() {
        guard isOpen, let next = stack.next, next.id != lastWritten else { return }
        services.write(next.clip, plain: plain)
        lastWritten = next.id
    }

    // MARK: - Colar

    /// A pessoa apertou ⌘V noutro app: o primeiro foi colado; o próximo sobe.
    func didPaste() {
        guard let done = withAnimation(Motion.stackAdvance, { stack.advance() }) else { return }
        try? services.store.touch(done.clip)
        let total = stack.count + pasted.count + 1
        let index = pasted.count + 1
        let mark = Pasted(id: done.id, label: Self.label(done.clip))
        withAnimation(Motion.stackAdvance) { pasted.append(mark) }
        Task { [weak self] in
            try? await Task.sleep(for: .seconds(3))
            withAnimation(.easeOut(duration: 0.2)) { self?.pasted.removeAll { $0.id == mark.id } }
        }
        if let next = stack.next {
            showToast("Colado \(index) de \(total) · próximo: \(Self.label(next.clip))")
            // O app de destino lê a área de transferência enquanto trata o ⌘V; espera antes de trocar.
            Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(250))
                self?.syncPasteboard()
            }
        } else {
            showToast("Pilha colada")
            lastWritten = nil
            if openedByHotkey {
                Task { [weak self] in
                    try? await Task.sleep(for: .seconds(1.2))
                    if self?.stack.isEmpty == true { self?.onEmptied?() }
                }
            }
        }
    }

    /// Sem Acessibilidade não dá para ver o ⌘V: a pessoa avança com “Próximo”.
    func manualNext() {
        didPaste()
        syncPasteboard()
    }

    /// Colar tudo (⌃⌥⌘V): todos em sequência, separados por quebra de linha.
    func pasteAll() async {
        guard !stack.isEmpty else { return }
        let separator = StackSeparator(rawValue: UserDefaults.standard.string(forKey: "stackSeparator") ?? "") ?? .newline
        let text = stack.items.map { $0.clip.kindRaw == "file" ? $0.clip.filePaths.joined(separator: separator.string) : $0.clip.text }
            .joined(separator: separator.string)
        services.copyText(text)
        let n = stack.count
        stack.removeAll()
        lastWritten = nil
        guard PasteSender.isTrusted else {
            showToast("Copiado — cole com ⌘V")
            services.requestTrustOnce()
            return
        }
        _ = await PasteSender.pasteCurrent(into: nil)
        showToast(n == 1 ? "1 item colado" : "\(n) itens colados")
        if openedByHotkey {
            try? await Task.sleep(for: .seconds(1.2))
            if stack.isEmpty { onEmptied?() }
        }
    }

    func showToast(_ text: String) {
        toastTask?.cancel()
        withAnimation(Motion.toastIn) { toast = text }
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: Motion.toastHold)
            guard !Task.isCancelled else { return }
            withAnimation(Motion.toastOut) { self?.toast = nil }
        }
    }
}
