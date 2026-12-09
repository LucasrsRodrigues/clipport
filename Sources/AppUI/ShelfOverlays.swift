import AppKit
import DesignSystem
import Quartz
import Store
import SwiftUI

/// Moldura comum das camadas acima da prateleira.
private struct OverlayCard: ViewModifier {
    var padding: CGFloat = 16
    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(Color.cp.bgCard, in: RoundedRectangle(cornerRadius: CP.radiusCard, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: CP.radiusCard, style: .continuous)
                    .strokeBorder(Color.cp.borderCard, lineWidth: CP.strokeHairline)
            }
            .shadow(color: .black.opacity(0.18), radius: 16, y: 8)
    }
}

private extension View {
    func overlayCard(padding: CGFloat = 16) -> some View { modifier(OverlayCard(padding: padding)) }
}

// MARK: - Filtros (Figma 02)

struct FiltersPopover: View {
    @Bindable var model: ShelfModel

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            section("Tipo") {
                ForEach(["text", "link", "image", "color", "file", "code"], id: \.self) { k in
                    let style = KindStyle.of(k)
                    chip(style.label, on: model.filter.kinds.contains(k)) {
                        Image(systemName: style.symbol).font(.system(size: 10)).foregroundStyle(style.color)
                    } action: { model.filter.kinds.formSymmetricDifference([k]) }
                }
            }
            if !model.apps.isEmpty {
                section("App") {
                    ForEach(model.apps, id: \.self) { app in
                        chip(app, on: model.filter.apps.contains(app)) { EmptyView() } action: {
                            model.filter.apps.formSymmetricDifference([app])
                        }
                    }
                }
            }
            if !model.pinboards.isEmpty {
                section("Pinboard") {
                    ForEach(model.pinboards, id: \.id) { board in
                        chip(board.name, on: model.filter.pinboards.contains(board.id)) {
                            Circle().fill(PinColor.of(board.colorRaw)).frame(width: 7, height: 7)
                        } action: { model.filter.pinboards.formSymmetricDifference([board.id]) }
                    }
                }
            }
            section("Data") {
                ForEach(ClipFilter.DateRange.allCases, id: \.self) { d in
                    chip(d.title, on: model.filter.date == d) { EmptyView() } action: {
                        model.filter.date = model.filter.date == d ? nil : d
                    }
                }
            }
            Text("Digite tipo:, app:, pin: ou data: na busca e complete com Tab.")
                .font(.system(size: 10)).foregroundStyle(Color.cp.labelTertiary)
        }
        .frame(width: 270, alignment: .leading)
        .overlayCard(padding: 14)
    }

    private func section<C: View>(_ title: String, @ViewBuilder _ chips: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased()).font(.system(size: 10, weight: .semibold)).foregroundStyle(Color.cp.labelTertiary)
            FlowLayout(spacing: 6) { chips() }
        }
    }

    private func chip<L: View>(_ title: String, on: Bool, @ViewBuilder leading: () -> L, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 5) {
                leading()
                Text(title).font(.system(size: 11, weight: on ? .semibold : .regular))
            }
            .foregroundStyle(on ? Color.cp.accent : Color.cp.labelPrimary)
            .padding(EdgeInsets(top: 4, leading: 8, bottom: 4, trailing: 8))
            .background(on ? Color.cp.accentSoft : Color.cp.bgControl, in: Capsule())
        }
        .buttonStyle(.plain)
    }
}

/// Quebra as fichas em linhas.
struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let h = rows.reduce(0) { $0 + $1.height } + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: proposal.width ?? rows.map(\.width).max() ?? 0, height: h)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.minX
            for i in row.indices {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: .init(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var indices: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows = [Row()]
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            if !rows[rows.count - 1].indices.isEmpty, rows[rows.count - 1].width + spacing + size.width > width {
                rows.append(Row())
            }
            var row = rows[rows.count - 1]
            row.width += (row.indices.isEmpty ? 0 : spacing) + size.width
            row.height = max(row.height, size.height)
            row.indices.append(i)
            rows[rows.count - 1] = row
        }
        return rows
    }
}

// MARK: - Novo / editar pinboard (Figma 03b)

struct PinboardPopover: View {
    let model: ShelfModel
    let editing: Pinboard?
    @State private var name = ""
    @State private var color = "red"
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(editing == nil ? "Novo pinboard" : "Editar pinboard").font(.system(size: 13, weight: .semibold))
            TextField("Nome", text: $name)
                .textFieldStyle(.plain)
                .font(.system(size: 13))
                .focused($focused)
                .onSubmit(save)
                .padding(EdgeInsets(top: 6, leading: 8, bottom: 6, trailing: 8))
                .background(Color.cp.bgControl, in: RoundedRectangle(cornerRadius: CP.radiusField, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: CP.radiusField, style: .continuous)
                        .strokeBorder(Color.cp.focusRing, lineWidth: 1.5)
                }
            HStack(spacing: 8) {
                ForEach(Pinboard.colors, id: \.self) { c in
                    Button { color = c } label: {
                        Circle().fill(PinColor.of(c)).frame(width: 20, height: 20)
                            .overlay { if color == c { Circle().strokeBorder(Color.cp.labelPrimary, lineWidth: 2).padding(-3) } }
                            .padding(3)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(c)
                }
            }
            HStack(spacing: 8) {
                Spacer()
                Button("Cancelar") { model.overlay = nil; model.focusSearch?() }
                    .buttonStyle(ShelfButtonStyle(filled: true))
                Button(editing == nil ? "Criar" : "Salvar", action: save)
                    .buttonStyle(ShelfButtonStyle(filled: true, accent: true))
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    .opacity(name.trimmingCharacters(in: .whitespaces).isEmpty ? 0.5 : 1)
            }
            .font(.system(size: 12, weight: .medium))
        }
        .frame(width: 290)
        .overlayCard()
        .onAppear {
            name = editing?.name ?? ""
            color = editing?.colorRaw ?? ((try? model.store.suggestedPinboardColor()) ?? "red")
            DispatchQueue.main.async { focused = true }
        }
    }

    private func save() {
        model.savePinboard(editing: editing?.id, name: name, color: color)
    }
}

// MARK: - Quick Look (Figma 05)

struct QuickLookView: View {
    let model: ShelfModel
    let item: ClipItem

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content.frame(maxWidth: .infinity, maxHeight: .infinity)
            Divider()
            Text("Espaço fecha · ← → próximo cartão · ↩ cola · ⌘C copia")
                .font(.system(size: 10)).foregroundStyle(Color.cp.labelSecondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(EdgeInsets(top: 7, leading: 12, bottom: 7, trailing: 12))
        }
        .frame(minWidth: 520, minHeight: 300)
        .background(Color.cp.bgCard)
        .clipShape(RoundedRectangle(cornerRadius: CP.radiusCard, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: CP.radiusCard, style: .continuous)
                .strokeBorder(Color.cp.borderCard, lineWidth: CP.strokeHairline)
        }
        .shadow(color: .black.opacity(0.22), radius: 20, y: 10)
        .id(item.id)
    }

    private var header: some View {
        let style = KindStyle.of(item.kindRaw)
        return HStack(spacing: 8) {
            Image(systemName: style.symbol).foregroundStyle(style.color).font(.system(size: 13, weight: .medium))
            VStack(alignment: .leading, spacing: 1) {
                Text(CardInfo.title(item)).font(.system(size: 13, weight: .semibold)).lineLimit(1)
                Text("\(CardInfo.footer(item, store: model.store)) · \(CardInfo.meta(item))")
                    .font(.system(size: 10)).foregroundStyle(Color.cp.labelSecondary).lineLimit(1)
            }
            Spacer()
            if item.kindRaw == "color" {
                Button("Copiar como rgb()", systemImage: "drop") { model.copyRGB(item) }
                    .buttonStyle(ShelfButtonStyle(filled: true))
            }
            if ShelfModel.canEdit(item) {
                Button("Editar", systemImage: "pencil") { model.startEdit(item) }
                    .buttonStyle(ShelfButtonStyle(filled: true))
            }
            if ShelfModel.canOpen(item) {
                Button(item.kindRaw == "link" ? "Abrir no navegador" : item.kindRaw == "image" ? "Abrir no Prévia" : "Abrir",
                       systemImage: "arrow.up.forward") { model.open(item) }
                    .buttonStyle(ShelfButtonStyle(filled: false))
            }
            Button { model.overlay = nil; model.focusSearch?() } label: {
                Image(systemName: "xmark").font(.system(size: 11, weight: .semibold)).foregroundStyle(Color.cp.labelSecondary)
                    .frame(width: 22, height: 22).contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .font(.system(size: 12, weight: .medium))
        .padding(EdgeInsets(top: 10, leading: 12, bottom: 10, trailing: 10))
        .background(Color.cp.bgCardHeader)
    }

    @ViewBuilder private var content: some View {
        switch item.kindRaw {
        case "image":
            if let url = model.store.blobURL(for: item), let image = NSImage(contentsOf: url) {
                Image(nsImage: image).resizable().aspectRatio(contentMode: .fit)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.black.opacity(0.04))
            }
        case "color":
            if let c = ColorValue(item.text) {
                VStack(spacing: 8) {
                    Text(item.text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
                        .font(.system(size: 24, weight: .medium, design: .monospaced))
                    Text("RGB \(c.r) \(c.g) \(c.b)").font(.system(size: 13, design: .monospaced))
                }
                .foregroundStyle(c.prefersLightText ? Color.white : Color.black)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(nsColor: c.nsColor))
            }
        case "file":
            if let first = item.filePaths.first {
                FilePreview(url: URL(fileURLWithPath: first))
            }
        case "link":
            VStack(alignment: .leading, spacing: 10) {
                Text(CardInfo.host(item.text) ?? "Link").font(.system(size: 20, weight: .semibold))
                Text(item.text).font(.system(size: 13)).foregroundStyle(Color.cp.kindLink).textSelection(.enabled)
                Text("A prévia da página fica desligada; ative em Ajustes quando chegar.")
                    .font(.system(size: 11)).foregroundStyle(Color.cp.labelTertiary)
            }
            .padding(20)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        default:
            ScrollView {
                Text(item.text)
                    .font(item.kindRaw == "code" ? .system(size: 13, design: .monospaced) : .system(size: 14))
                    .lineSpacing(3)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
            }
        }
    }
}

/// Prévia nativa de arquivos (PDF, imagens, documentos).
struct FilePreview: NSViewRepresentable {
    let url: URL
    func makeNSView(context: Context) -> QLPreviewView {
        let v = QLPreviewView(frame: .zero, style: .compact)!
        v.previewItem = url as NSURL
        return v
    }
    func updateNSView(_ v: QLPreviewView, context: Context) {
        if (v.previewItem as? NSURL) != url as NSURL { v.previewItem = url as NSURL }
    }
}

// MARK: - Editar (Figma 05b)

struct EditorView: View {
    let model: ShelfModel
    let item: ClipItem
    @State private var title = ""
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Image(systemName: KindStyle.of(item.kindRaw).symbol)
                    .foregroundStyle(KindStyle.of(item.kindRaw).color).font(.system(size: 12, weight: .medium))
                TextField("Título", text: $title)
                    .textFieldStyle(.plain)
                    .font(.system(size: 13, weight: .semibold))
                    .padding(EdgeInsets(top: 3, leading: 6, bottom: 3, trailing: 6))
                    .background(Color.cp.bgControl, in: RoundedRectangle(cornerRadius: CP.radiusControl))
                    .fixedSize()
                Spacer()
                Text(CardInfo.meta(item).split(separator: " · ").reversed().joined(separator: " · "))
                    .font(.system(size: 10)).foregroundStyle(Color.cp.labelSecondary)
            }
            TextEditor(text: $text)
                .font(item.kindRaw == "code" ? .system(size: 13, design: .monospaced) : .system(size: 13))
                .scrollContentBackground(.hidden)
                .focused($focused)
                .padding(8)
                .frame(height: 96)
                .background(Color.cp.bgCard, in: RoundedRectangle(cornerRadius: CP.radiusField, style: .continuous))
                .overlay {
                    RoundedRectangle(cornerRadius: CP.radiusField, style: .continuous)
                        .strokeBorder(Color.cp.focusRing, lineWidth: 1.5)
                }
            HStack(spacing: 8) {
                Text("Salvar cria um item novo no topo; o original fica.")
                    .font(.system(size: 10)).foregroundStyle(Color.cp.labelTertiary)
                Spacer()
                Button("Cancelar") { model.overlay = nil; model.focusSearch?() }
                    .buttonStyle(ShelfButtonStyle(filled: true))
                Button("Salvar", action: save)
                    .buttonStyle(ShelfButtonStyle(filled: true, accent: true))
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .font(.system(size: 12, weight: .medium))
        }
        .overlayCard(padding: 14)
        .onAppear {
            title = item.title ?? ""
            text = item.text
            DispatchQueue.main.async { focused = true }
        }
        .background { SaveTrigger(action: save) }
    }

    func save() {
        guard !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        model.saveEdit(item, text: text, title: title)
    }
}

/// ⌘S / ⌘↩ salvam o editor (o painel repassa a tecla por notificação).
private struct SaveTrigger: View {
    let action: () -> Void
    var body: some View {
        Color.clear.onReceive(NotificationCenter.default.publisher(for: ShelfController.saveEditor)) { _ in action() }
    }
}

// MARK: - Confirmação

struct ConfirmView: View {
    let model: ShelfModel
    let confirm: ShelfModel.Confirm

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(confirm.title).font(.system(size: 13, weight: .semibold))
            Text(confirm.message).font(.system(size: 12)).foregroundStyle(Color.cp.labelSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Spacer()
                Button("Cancelar") { model.overlay = nil; model.focusSearch?() }
                    .buttonStyle(ShelfButtonStyle(filled: true))
                Button(confirm.button, role: .destructive) { model.confirm(confirm) }
                    .buttonStyle(DangerButtonStyle())
            }
            .font(.system(size: 12, weight: .medium))
            .padding(.top, 4)
        }
        .frame(width: 320, alignment: .leading)
        .overlayCard()
    }
}

struct DangerButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(.white)
            .padding(EdgeInsets(top: 4, leading: 10, bottom: 4, trailing: 10))
            .background(Color.cp.statusDanger, in: RoundedRectangle(cornerRadius: CP.radiusControl))
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}
