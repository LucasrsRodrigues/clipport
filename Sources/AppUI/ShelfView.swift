import AppKit
import DesignSystem
import Store
import SwiftUI
import UniformTypeIdentifiers

/// Tudo o que o painel desenha: a prateleira embaixo e, quando há, a camada por cima dela
/// (filtros, novo pinboard, Quick Look, editor, confirmação). O painel cresce para caber.
struct ShelfRoot: View {
    @Bindable var model: ShelfModel
    let onSearchField: (NSTextField) -> Void

    var body: some View {
        VStack(spacing: 0) {
            Spacer(minLength: 0)
            ShelfView(model: model, onSearchField: onSearchField)
                .frame(height: CP.sizeShelfH)
        }
        .overlayPreferenceValue(AnchorKey.self) { anchors in
            GeometryReader { geo in
                if let overlay = model.overlay {
                    overlayLayer(overlay, anchors: anchors, geo: geo)
                }
            }
        }
    }

    @ViewBuilder
    private func overlayLayer(_ overlay: ShelfModel.Overlay, anchors: [String: Anchor<CGRect>], geo: GeometryProxy) -> some View {
        let room = geo.size.height - CP.sizeShelfH
        ZStack(alignment: .bottomLeading) {
            // Clique fora da camada fecha (Cancelar).
            Color.black.opacity(0.001)
                .frame(height: max(room, 0))
                .frame(maxHeight: .infinity, alignment: .top)
                .onTapGesture { close(overlay) }
            content(overlay, maxHeight: room - 16)
                .frame(maxWidth: .infinity, alignment: alignment(overlay))
                .padding(.leading, leading(overlay, anchors: anchors, geo: geo))
                .padding(.bottom, CP.sizeShelfH + 8)
                .transition(.scale(scale: 0.96, anchor: .bottom).combined(with: .opacity))
        }
        .animation(Motion.popover, value: overlay)
    }

    private func alignment(_ o: ShelfModel.Overlay) -> Alignment {
        switch o {
        case .filters, .pinboardEditor: .leading
        default: .center
        }
    }

    private func leading(_ o: ShelfModel.Overlay, anchors: [String: Anchor<CGRect>], geo: GeometryProxy) -> CGFloat {
        switch o {
        case .filters: 16
        case .pinboardEditor: anchors["plus"].map { min(max(geo[$0].minX - 20, 16), geo.size.width - 360) } ?? 16
        default: 0
        }
    }

    @ViewBuilder
    private func content(_ o: ShelfModel.Overlay, maxHeight: CGFloat) -> some View {
        switch o {
        case .filters:
            FiltersPopover(model: model)
        case .pinboardEditor(let editing):
            PinboardPopover(model: model, editing: model.pinboards.first { $0.id == editing })
        case .quickLook:
            if let item = model.selectedItem {
                QuickLookView(model: model, item: item)
                    .frame(maxWidth: 760, maxHeight: min(480, maxHeight))
            }
        case .editor(let id):
            if let item = model.item(id) {
                EditorView(model: model, item: item).frame(width: 560)
            }
        case .confirm(let c):
            ConfirmView(model: model, confirm: c)
        }
    }

    private func close(_ o: ShelfModel.Overlay) {
        model.overlay = nil
        model.focusSearch?()
    }
}

/// Posição de botões que abrem camadas (filtros, “+”).
struct AnchorKey: PreferenceKey {
    static let defaultValue: [String: Anchor<CGRect>] = [:]
    static func reduce(value: inout [String: Anchor<CGRect>], nextValue: () -> [String: Anchor<CGRect>]) {
        value.merge(nextValue()) { $1 }
    }
}

/// Prateleira do histórico (Figma 01–03): barra de cima + fileira de cartões.
struct ShelfView: View {
    @Bindable var model: ShelfModel
    let onSearchField: (NSTextField) -> Void

    var body: some View {
        VStack(spacing: 0) {
            topBar.zIndex(1)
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
            SearchBox(model: model, onField: onSearchField)
            Button { model.overlay = model.overlay == .filters ? nil : .filters; model.refreshApps() } label: {
                Image(systemName: "line.3.horizontal.decrease")
                    .font(.system(size: 13, weight: .medium))
                    .foregroundStyle(model.filter.isEmpty ? Color.cp.labelSecondary : Color.cp.accent)
                    .frame(width: 26, height: 26)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Filtros")
            .anchorPreference(key: AnchorKey.self, value: .bounds) { ["filter": $0] }
            tabs
            Spacer(minLength: 0)
            if model.isSearching {
                Text(model.items.count == 1 ? "1 resultado" : "\(model.items.count) resultados")
                    .font(.system(size: 11)).foregroundStyle(Color.cp.labelSecondary)
                    .fixedSize()
            }
            if model.services.isPaused { PausedPill(services: model.services) }
            Button { model.onOpenStack?() } label: {
                Label("Pilha", systemImage: "square.stack.3d.up").font(.system(size: 12, weight: .medium))
            }
            .buttonStyle(ShelfButtonStyle(filled: true))
            .help("Abrir a Pilha (⇧⌘C)")
            moreMenu
        }
        .padding(EdgeInsets(top: 14, leading: 16, bottom: 6, trailing: 16))
        .frame(height: 48)
    }

    private var tabs: some View {
        HStack(spacing: 4) {
            TabChip(title: "Histórico", leading: .icon("clock"), selected: model.tab == nil, highlighted: false)
                .onTapGesture { model.selectTab(nil) }
            ForEach(model.pinboards, id: \.id) { board in
                TabChip(title: board.name, leading: .dot(PinColor.of(board.colorRaw)),
                        selected: model.tab == board.id, highlighted: model.dropTarget == board.id)
                    .onTapGesture(count: 2) { model.overlay = .pinboardEditor(editing: board.id) }
                    .onTapGesture { model.selectTab(board.id) }
                    .contextMenu {
                        Button("Editar…") { model.overlay = .pinboardEditor(editing: board.id) }
                        Button("Excluir…", role: .destructive) { model.askDeletePinboard(board) }
                    }
                    .onDrag { DragPayload.pinboardProvider(board.id) }
                    .onDrop(of: [DragPayload.itemType, DragPayload.pinboardType],
                            isTargeted: Binding(get: { model.dropTarget == board.id },
                                                set: { model.dropTarget = $0 ? board.id : (model.dropTarget == board.id ? nil : model.dropTarget) })) { providers in
                        DragPayload.handleDrop(providers, on: board.id, model: model)
                    }
            }
            Button { model.overlay = .pinboardEditor(editing: nil) } label: {
                Image(systemName: "plus").font(.system(size: 12, weight: .medium))
                    .foregroundStyle(Color.cp.labelSecondary)
                    .frame(width: 20, height: 20).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Novo pinboard (⇧⌘N)")
            .anchorPreference(key: AnchorKey.self, value: .bounds) { ["plus": $0] }
        }
        .animation(Motion.tabSwitch, value: model.pinboards.map(\.id))
    }

    private var moreMenu: some View {
        Menu {
            Picker("Manter histórico", selection: Binding(
                get: { model.services.retention },
                set: { model.services.retention = $0; model.reload() })) {
                ForEach(Retention.allCases, id: \.self) { Text($0.title).tag($0) }
            }
            Button("Novo pinboard…") { model.overlay = .pinboardEditor(editing: nil) }
            Divider()
            Button("Ajustes…") { model.onOpenSettings?() }
        } label: {
            Image(systemName: "ellipsis").font(.system(size: 13, weight: .medium)).foregroundStyle(Color.cp.labelSecondary)
                .frame(width: 36, height: 24)
        }
        .menuStyle(.borderlessButton)
        .menuIndicator(.hidden)
        .fixedSize()
    }

    // MARK: - Cartões

    private var cards: some View {
        ZStack {
            if model.items.isEmpty {
                emptyState
            } else {
                cardRow.opacity(model.services.isPaused ? 0.55 : 1)
            }
        }
        .id(model.tab)
        // Trocar de aba: slide de 16 pt na direção + crossfade (Figma 03 [1]).
        .transition(.asymmetric(
            insertion: .offset(x: Motion.reduceMotion ? 0 : 16 * model.tabDirection).combined(with: .opacity),
            removal: .opacity))
    }

    @ViewBuilder private var emptyState: some View {
        if model.isSearching && !model.query.isEmpty {
            // 09c: termo buscado, o que a busca cobre e Limpar busca.
            VStack(spacing: 6) {
                Image(systemName: "magnifyingglass").font(.system(size: 26)).foregroundStyle(Color.cp.labelTertiary)
                Text("Nada encontrado para “\(model.query)”").font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(Color.cp.labelPrimary).lineLimit(1)
                Text("A busca olha texto, links, nomes de arquivo e o texto das imagens.\nTente outra palavra ou limpe os filtros.")
                    .multilineTextAlignment(.center)
                    .font(.system(size: 11)).foregroundStyle(Color.cp.labelSecondary)
                Button("Limpar busca") {
                    let keep = model.selection
                    model.clearSearch()
                    model.filter = .init()
                    model.selection = keep ?? model.items.first?.id
                }
                .buttonStyle(ShelfButtonStyle(filled: true))
                .font(.system(size: 11, weight: .medium))
                .padding(.top, 4)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            plainEmptyState
        }
    }

    private var plainEmptyState: some View {
        VStack(spacing: 6) {
            let pinned = model.currentPinboard != nil && !model.isSearching
            Image(systemName: model.isSearching ? "magnifyingglass" : pinned ? "pin" : "clipboard")
                .font(.system(size: 24)).foregroundStyle(Color.cp.labelTertiary)
            Text(model.isSearching ? "Nada encontrado" : pinned ? "Nada fixado aqui" : "Nada copiado ainda")
                .font(.system(size: 13, weight: .medium)).foregroundStyle(Color.cp.labelSecondary)
            Text(model.isSearching ? "Tente outra palavra ou tire um filtro."
                 : pinned ? "Arraste um cartão para esta aba ou use Fixar em no menu do cartão."
                 : "Copie algo em qualquer app e ele aparece aqui.")
                .font(.system(size: 11)).foregroundStyle(Color.cp.labelTertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var cardRow: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                LazyHStack(spacing: CP.spaceLg) {
                    ForEach(Array(model.items.enumerated()), id: \.element.id) { i, item in
                        ClipCard(item: item, store: model.store, index: i < 9 ? i + 1 : nil,
                                 selected: item.id == model.selection,
                                 pinnedContext: model.currentPinboard != nil,
                                 renaming: model.renaming == item.id,
                                 onRename: { model.commitRename(item, title: $0) },
                                 onCancelRename: { model.cancelRename() })
                            .id(item.id)
                            .transition(.asymmetric(insertion: .move(edge: .leading).combined(with: .opacity),
                                                    removal: .opacity))
                            .onTapGesture(count: 2) { model.selection = item.id; model.pasteSelected(plain: false) }
                            .onTapGesture { withAnimation(Motion.select) { model.selection = item.id } }
                            .onDrag { DragPayload.provider(for: item, store: model.store) }
                            .contextMenu { CardMenu(model: model, item: item) }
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

    @ViewBuilder private var toast: some View {
        if let toast = model.toast {
            HStack(spacing: 10) {
                if let symbol = toast.symbol { Image(systemName: symbol).font(.system(size: 12, weight: .medium)) }
                Text(toast.text).font(.system(size: 12, weight: .medium))
                if toast.undo {
                    Button("Desfazer") { _ = model.undoDelete() }
                        .buttonStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.cp.accent)
                }
            }
            .foregroundStyle(.white)
            .padding(EdgeInsets(top: 6, leading: 12, bottom: 6, trailing: 12))
            .background(Color.black.opacity(0.78), in: Capsule())
            .padding(.top, 10)
            .transition(.move(edge: .top).combined(with: .opacity))
        }
    }
}

// MARK: - Menu de contexto do cartão (Figma 03 [3])

struct CardMenu: View {
    let model: ShelfModel
    let item: ClipItem

    var body: some View {
        let app = NSWorkspace.shared.frontmostApplication?.localizedName ?? "app ativo"
        Button("Colar no \(app)", systemImage: "doc.on.clipboard") { model.selection = item.id; model.onPaste?(item, false) }
            .keyboardShortcut(.return, modifiers: [])
        Button("Colar como texto simples", systemImage: "textformat") { model.selection = item.id; model.onPaste?(item, true) }
            .keyboardShortcut(.return, modifiers: .shift)
        Button("Copiar", systemImage: "doc.on.doc") { model.copy(item) }
            .keyboardShortcut("c")
        Divider()
        Button("Pré-visualizar", systemImage: "eye") { model.selection = item.id; model.overlay = .quickLook }
            .keyboardShortcut(.space, modifiers: [])
        if ShelfModel.canEdit(item) {
            Button("Editar…", systemImage: "pencil") { model.startEdit(item) }
                .keyboardShortcut("e")
        }
        Button("Renomear…", systemImage: "character.cursor.ibeam") { model.startRename(item) }
            .keyboardShortcut("r")
        if ShelfModel.canOpen(item) {
            Button(item.kindRaw == "image" ? "Abrir no Prévia" : "Abrir", systemImage: "arrow.up.forward.app") { model.open(item) }
                .keyboardShortcut("o")
        }
        if item.kindRaw == "color" {
            Button("Copiar como rgb()", systemImage: "drop") { model.copyRGB(item) }
                .keyboardShortcut("c", modifiers: [.command, .option])
        }
        Divider()
        Menu("Fixar em", systemImage: "pin") {
            ForEach(model.pinboards, id: \.id) { board in
                Toggle(isOn: Binding(get: { item.pinboards.contains { $0.id == board.id } },
                                     set: { _ in model.togglePin(item, board) })) {
                    Text(board.name)
                }
            }
            if !model.pinboards.isEmpty { Divider() }
            Button("Novo pinboard…", systemImage: "plus") { model.overlay = .pinboardEditor(editing: nil) }
                .keyboardShortcut("n", modifiers: [.command, .shift])
        }
        Button("Adicionar à Pilha", systemImage: "square.stack.3d.up") { model.addToStack(item) }
            .keyboardShortcut("c", modifiers: [.command, .shift])
        Divider()
        if let board = model.currentPinboard {
            Button("Desafixar de \(board.name)") { model.unpinFromCurrent(item) }
        }
        Button("Excluir", systemImage: "trash", role: .destructive) { model.requestDelete(item) }
            .keyboardShortcut(.delete)
    }
}

// MARK: - Peças

/// Aba de pinboard (Figma: Tab Chip, Leading=Icon/Dot, State=Default/Selected).
struct TabChip: View {
    enum Leading { case icon(String), dot(Color) }
    let title: String
    let leading: Leading
    let selected: Bool
    let highlighted: Bool

    var body: some View {
        HStack(spacing: 6) {
            switch leading {
            case .icon(let s):
                Image(systemName: s).font(.system(size: 12, weight: .medium))
                    .foregroundStyle(selected ? Color.cp.accent : Color.cp.labelSecondary)
            case .dot(let c):
                Circle().fill(c).frame(width: 7, height: 7)
            }
            Text(title)
                .font(.system(size: 12, weight: selected ? .semibold : .regular))
                .foregroundStyle(selected ? Color.cp.labelPrimary : Color.cp.labelSecondary)
                .lineLimit(1)
        }
        .padding(EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10))
        .background(highlighted ? Color.cp.accentSoft : selected ? Color.cp.bgSelected : Color.clear, in: Capsule())
        .contentShape(Capsule())
        .animation(Motion.select, value: highlighted)
    }
}

/// Campo de busca com fichas de filtro (Figma: Search Field + Filter Token).
struct SearchBox: View {
    @Bindable var model: ShelfModel
    let onField: (NSTextField) -> Void

    var body: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass").font(.system(size: 12)).foregroundStyle(Color.cp.labelSecondary)
            ForEach(model.tokens) { token in
                FilterToken(token: token) { model.remove(token) }
            }
            PlainField(text: $model.query, placeholder: model.tokens.isEmpty ? "Buscar" : "", onField: onField)
                .frame(minWidth: 60)
            if let completion = model.completion {
                Text("\(completion.label)  ⇥")
                    .font(.system(size: 10, weight: .medium)).foregroundStyle(Color.cp.accent)
                    .lineLimit(1).fixedSize()
            } else {
                KeyCap(text: "⌘F")
            }
        }
        .padding(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 6))
        .frame(height: 28)
        // 260 pt (Figma); cresce com as fichas de filtro.
        .frame(width: min(260 + 150 * CGFloat(model.tokens.count), 560), alignment: .leading)
        .background(Color.cp.bgControl, in: RoundedRectangle(cornerRadius: CP.radiusField, style: .continuous))
    }
}

struct FilterToken: View {
    let token: ShelfModel.Token
    let onRemove: () -> Void
    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: token.symbol).font(.system(size: 10, weight: .medium))
            Text(token.label).font(.system(size: 11, weight: .medium)).lineLimit(1)
            Button(action: onRemove) {
                Image(systemName: "xmark").font(.system(size: 8, weight: .bold))
            }
            .buttonStyle(.plain)
        }
        .foregroundStyle(Color.cp.accent)
        .padding(EdgeInsets(top: 2, leading: 6, bottom: 2, trailing: 6))
        .background(Color.cp.accentSoft, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
        .fixedSize()
    }
}

struct KeyCap: View {
    let text: String
    var body: some View {
        Text(text)
            .font(.system(size: 10, weight: .medium)).foregroundStyle(Color.cp.labelSecondary)
            .padding(EdgeInsets(top: 1, leading: 5, bottom: 1, trailing: 5))
            .background(Color.cp.bgControl, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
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
        f.setContentHuggingPriority(.defaultLow, for: .horizontal)
        onField(f)
        return f
    }

    func updateNSView(_ f: NSTextField, context: Context) {
        if f.stringValue != text { f.stringValue = text }
        if f.placeholderString != placeholder { f.placeholderString = placeholder }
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
    var accent = false
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(accent ? Color.cp.labelOnAccent : Color.cp.labelPrimary)
            .padding(EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10))
            .background(accent ? Color.cp.accent : filled ? Color.cp.bgControl : .clear,
                        in: RoundedRectangle(cornerRadius: CP.radiusControl))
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

/// Arrastar: para outro app leva o conteúdo original; para uma aba fixa o item (Figma 01 [6], 03 [4]).
@MainActor
enum DragPayload {
    static let itemType = UTType(exportedAs: "app.clipport.item-id")
    static let pinboardType = UTType(exportedAs: "app.clipport.pinboard-id")

    static func provider(for item: ClipItem, store: ClipStore) -> NSItemProvider {
        let p: NSItemProvider
        switch item.kindRaw {
        case "image":
            p = store.blobURL(for: item).flatMap { NSItemProvider(contentsOf: $0) } ?? NSItemProvider(object: item.text as NSString)
        case "file":
            p = item.filePaths.first.flatMap { NSItemProvider(contentsOf: URL(fileURLWithPath: $0)) }
                ?? NSItemProvider(object: item.text as NSString)
        case "link":
            p = URL(string: item.text).map { NSItemProvider(object: $0 as NSURL) } ?? NSItemProvider(object: item.text as NSString)
        default:
            p = NSItemProvider(object: item.text as NSString)
        }
        let id = Data(item.id.uuidString.utf8)
        p.registerDataRepresentation(forTypeIdentifier: itemType.identifier, visibility: .ownProcess) { done in
            done(id, nil)
            return nil
        }
        return p
    }

    static func pinboardProvider(_ id: UUID) -> NSItemProvider {
        let p = NSItemProvider()
        let data = Data(id.uuidString.utf8)
        p.registerDataRepresentation(forTypeIdentifier: pinboardType.identifier, visibility: .ownProcess) { done in
            done(data, nil)
            return nil
        }
        return p
    }

    static func handleDrop(_ providers: [NSItemProvider], on board: UUID, model: ShelfModel) -> Bool {
        guard let p = providers.first else { return false }
        for type in [itemType, pinboardType] where p.hasItemConformingToTypeIdentifier(type.identifier) {
            _ = p.loadDataRepresentation(forTypeIdentifier: type.identifier) { data, _ in
                guard let data, let id = UUID(uuidString: String(decoding: data, as: UTF8.self)) else { return }
                DispatchQueue.main.async {
                    MainActor.assumeIsolated {
                        if type == itemType { model.pin(itemID: id, to: board) } else { model.movePinboard(id, before: board) }
                    }
                }
            }
            return true
        }
        return false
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

/// 09b: "Captura pausada até HH:MM" + Retomar.
struct PausedPill: View {
    let services: AppServices
    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: "pause.fill").font(.system(size: 8))
                Text(services.pausedUntil.map { "Captura pausada até \($0.formatted(date: .omitted, time: .shortened))" }
                     ?? "Captura pausada")
            }
            .foregroundStyle(Color.cp.accent)
            Button("Retomar") { services.resume() }
                .buttonStyle(.plain)
                .foregroundStyle(Color.cp.labelSecondary)
        }
        .font(.system(size: 11, weight: .medium))
        .padding(EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10))
        .background(Color.cp.accentSoft, in: Capsule())
        .fixedSize()
    }
}
