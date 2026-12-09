import AppKit
import DesignSystem
import Store
import SwiftUI

/// Prateleira do histórico (Figma 01): barra de cima + fileira de cartões.
struct ShelfView: View {
    @Bindable var model: ShelfModel
    /// Recebe o campo de busca para o painel pôr o foco nele.
    let onSearchField: (NSTextField) -> Void

    var body: some View {
        VStack(spacing: 0) {
            topBar
            cards
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            ZStack {
                VisualEffect()
                Color.cp.bgShelf
            }
        }
        .clipShape(RoundedRectangle(cornerRadius: CP.radiusPanel, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: CP.radiusPanel, style: .continuous)
                .strokeBorder(Color.cp.borderCard, lineWidth: CP.strokeHairline)
        }
        .overlay(alignment: .top) { toast }
        // Entrada: sobe 24 pt + fade; saída: desce 12 pt + fade (Reduzir movimento: só fade).
        .offset(y: model.presented || Motion.reduceMotion ? 0 : 24)
        .opacity(model.presented ? 1 : 0)
    }

    // MARK: - Barra de cima

    private var topBar: some View {
        HStack(spacing: 8) {
            SearchBox(text: $model.query, onField: onSearchField)
                .frame(width: 260, height: 28)
            HStack(spacing: 4) {
                // Pinboards chegam na Onda 3; por enquanto só o histórico.
                HStack(spacing: 6) {
                    Image(systemName: "clock").font(.system(size: 12, weight: .medium)).foregroundStyle(Color.cp.accent)
                    Text("Histórico").font(.system(size: 12, weight: .semibold)).foregroundStyle(Color.cp.labelPrimary)
                }
                .padding(EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10))
                .background(Color.cp.bgSelected, in: Capsule())
            }
            Spacer(minLength: 0)
            Button {} label: {
                Label("Pilha", systemImage: "square.stack.3d.up").font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(ShelfButtonStyle(filled: true))
            .disabled(true)
            .opacity(0.5)
            .help("A Pilha chega numa próxima versão")
            moreMenu
        }
        .padding(EdgeInsets(top: 14, leading: 16, bottom: 6, trailing: 16))
        .frame(height: 48)
    }

    private var moreMenu: some View {
        Menu {
            Picker("Manter histórico", selection: Binding(
                get: { model.services.retention },
                set: { model.services.retention = $0; model.reload() })) {
                ForEach(Retention.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Divider()
            Button("Ajustes…") {}.disabled(true)
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.cp.labelSecondary)
                .frame(width: 36, height: 24)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    // MARK: - Cartões

    @ViewBuilder private var cards: some View {
        if model.items.isEmpty {
            VStack(spacing: 6) {
                Image(systemName: model.query.isEmpty ? "clipboard" : "magnifyingglass")
                    .font(.system(size: 24)).foregroundStyle(Color.cp.labelTertiary)
                Text(model.query.isEmpty ? "Nada copiado ainda" : "Nada encontrado para “\(model.query)”")
                    .font(.system(size: 13, weight: .medium)).foregroundStyle(Color.cp.labelSecondary)
                if model.query.isEmpty {
                    Text("Copie algo em qualquer app e ele aparece aqui.")
                        .font(.system(size: 11)).foregroundStyle(Color.cp.labelTertiary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollViewReader { proxy in
                ScrollView(.horizontal, showsIndicators: false) {
                    LazyHStack(spacing: CP.spaceLg) {
                        ForEach(Array(model.items.enumerated()), id: \.element.id) { i, item in
                            ClipCard(item: item, store: model.store, index: i < 9 ? i + 1 : nil,
                                     selected: item.id == model.selection)
                                .id(item.id)
                                .transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity),
                                                        removal: .opacity))
                                .onTapGesture(count: 2) { model.selection = item.id; model.pasteSelected(plain: false) }
                                .onTapGesture { withAnimation(Motion.select) { model.selection = item.id } }
                                .onDrag { DragPayload.provider(for: item, store: model.store) }
                        }
                    }
                    .padding(EdgeInsets(top: 12, leading: 16, bottom: 16, trailing: 16))
                }
                .onChange(of: model.selection) { _, id in
                    guard let id else { return }
                    withAnimation(Motion.reduceMotion ? nil : .easeOut(duration: 0.2)) { proxy.scrollTo(id) }
                }
                .onChange(of: model.query) { _, _ in
                    if let first = model.items.first?.id { proxy.scrollTo(first, anchor: .leading) }
                }
            }
        }
    }

    @ViewBuilder private var toast: some View {
        if let text = model.toast {
            Text(text)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(.white)
                .padding(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
                .background(Color.black.opacity(0.78), in: Capsule())
                .padding(.top, 10)
                .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

// MARK: - Peças

/// Campo de busca (Figma: Search Field 260 × 28). NSTextField para o painel controlar o foco.
struct SearchBox: View {
    @Binding var text: String
    let onField: (NSTextField) -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Color.cp.labelSecondary)
            PlainField(text: $text, placeholder: "Buscar", onField: onField)
            Text("⌘F")
                .font(.system(size: 10, weight: .medium)).foregroundStyle(Color.cp.labelSecondary)
                .padding(EdgeInsets(top: 1, leading: 5, bottom: 1, trailing: 5))
                .background(Color.cp.bgControl, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
        }
        .padding(EdgeInsets(top: 5, leading: 8, bottom: 5, trailing: 8))
        .background(Color.cp.bgControl, in: RoundedRectangle(cornerRadius: CP.radiusField, style: .continuous))
    }
}

struct PlainField: NSViewRepresentable {
    @Binding var text: String
    let placeholder: String
    let onField: (NSTextField) -> Void

    func makeNSView(context: Context) -> NSTextField {
        let f = NSTextField()
        f.isBordered = false
        f.drawsBackground = false
        f.focusRingType = .none
        f.font = .systemFont(ofSize: 13)
        f.placeholderString = placeholder
        f.cell?.isScrollable = true
        f.cell?.wraps = false
        f.delegate = context.coordinator
        onField(f)
        return f
    }

    func updateNSView(_ f: NSTextField, context: Context) {
        if f.stringValue != text { f.stringValue = text }
    }

    func makeCoordinator() -> Coordinator { Coordinator(text: $text) }

    final class Coordinator: NSObject, NSTextFieldDelegate {
        var text: Binding<String>
        init(text: Binding<String>) { self.text = text }
        func controlTextDidChange(_ note: Notification) {
            if let f = note.object as? NSTextField { text.wrappedValue = f.stringValue }
        }
    }
}

struct ShelfButtonStyle: ButtonStyle {
    let filled: Bool
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(Color.cp.labelPrimary)
            .padding(EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10))
            .background(filled ? Color.cp.bgControl : .clear, in: RoundedRectangle(cornerRadius: CP.radiusControl))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

struct VisualEffect: NSViewRepresentable {
    func makeNSView(context: Context) -> NSVisualEffectView {
        let v = NSVisualEffectView()
        v.material = .hudWindow
        v.blendingMode = .behindWindow
        v.state = .active
        return v
    }
    func updateNSView(_ v: NSVisualEffectView, context: Context) {}
}

/// Arrastar um cartão para outro app leva o conteúdo original (Figma 01 [6]).
@MainActor
enum DragPayload {
    static func provider(for item: ClipItem, store: ClipStore) -> NSItemProvider {
        switch item.kindRaw {
        case "image":
            if let url = store.blobURL(for: item), let p = NSItemProvider(contentsOf: url) { return p }
        case "file":
            if let first = item.filePaths.first, let p = NSItemProvider(contentsOf: URL(fileURLWithPath: first)) { return p }
        case "link":
            if let url = URL(string: item.text) { return NSItemProvider(object: url as NSURL) }
        default: break
        }
        return NSItemProvider(object: item.text as NSString)
    }
}

extension Retention {
    var title: String {
        switch self {
        case .day: "1 dia"
        case .week: "1 semana"
        case .month: "1 mês"
        case .year: "1 ano"
        case .forever: "Sempre"
        }
    }
}
