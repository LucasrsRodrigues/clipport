import AppKit
import DesignSystem
import Store
import SwiftUI

/// Cartão da prateleira (Figma: componente ClipCard, 220 × 240, 6 tipos × Default/Selected).
struct ClipCard: View {
    let item: ClipItem
    let store: ClipStore
    let index: Int?
    let selected: Bool
    /// Na aba de um pinboard a meta diz "fixado · App" (Figma 03).
    var pinnedContext = false
    var renaming = false
    var onRename: (String) -> Void = { _ in }
    var onCancelRename: () -> Void = {}
    @State private var hovering = false
    @State private var draft = ""
    @FocusState private var titleFocused: Bool

    private var kind: KindStyle { KindStyle.of(item.kindRaw) }
    private var color: ColorValue? { item.kindRaw == "color" ? ColorValue(item.text) : nil }

    var body: some View {
        VStack(spacing: 0) {
            header
            body(for: item.kindRaw)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .clipped()
            footer
        }
        .frame(width: CP.sizeCardW, height: CP.sizeCardH)
        .background(Color.cp.bgCard)
        .clipShape(RoundedRectangle(cornerRadius: CP.radiusCard, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: CP.radiusCard, style: .continuous)
                .strokeBorder(Color.cp.borderCard, lineWidth: CP.strokeHairline)
        }
        .overlay {
            if selected {
                RoundedRectangle(cornerRadius: CP.radiusCard, style: .continuous)
                    .strokeBorder(Color.cp.focusRing, lineWidth: CP.strokeFocus)
            }
        }
        // Elevation/Card; no hover sobe para 0/6/16 (Figma 01 [6]).
        .shadow(color: .black.opacity(hovering ? 0.16 : 0.10), radius: hovering ? 8 : 3, y: hovering ? 6 : 2)
        .animation(Motion.select, value: hovering)
        .animation(Motion.select, value: selected)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(CardInfo.title(item)), \(CardInfo.meta(item))")
        .accessibilityAddTraits(selected ? .isSelected : [])
    }

    // MARK: - Cabeçalho

    private var header: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) {
                Image(systemName: kind.symbol)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(kind.color)
                    .frame(width: 16, height: 16)
                if renaming {
                    // Renomear (⌘R): ↩ salva, esc cancela; vazio volta ao título automático.
                    TextField(CardInfo.title(item), text: $draft)
                        .textFieldStyle(.plain)
                        .font(.system(size: 12, weight: .semibold))
                        .focused($titleFocused)
                        .onSubmit { onRename(draft) }
                        .onExitCommand(perform: onCancelRename)
                        .padding(.horizontal, 4)
                        .background(Color.cp.bgCard, in: RoundedRectangle(cornerRadius: 4))
                        .overlay { RoundedRectangle(cornerRadius: 4).strokeBorder(Color.cp.focusRing, lineWidth: 1) }
                        .onAppear {
                            draft = item.title ?? ""
                            DispatchQueue.main.async { titleFocused = true }
                        }
                } else {
                    Text(CardInfo.title(item))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.cp.labelPrimary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
                if let icon = CardInfo.appIcon(item.sourceBundleID) {
                    Image(nsImage: icon).resizable().frame(width: 20, height: 20)
                }
            }
            .frame(height: 20)
            Text(pinnedContext ? ["fixado", item.sourceAppName].compactMap { $0 }.joined(separator: " · ") : CardInfo.meta(item))
                .font(.system(size: 10))
                .foregroundStyle(Color.cp.labelSecondary)
                .lineLimit(1)
        }
        .padding(EdgeInsets(top: 10, leading: 12, bottom: 8, trailing: 12))
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color.cp.bgCardHeader)
    }

    // MARK: - Corpo por tipo

    @ViewBuilder
    private func body(for kindRaw: String) -> some View {
        switch kindRaw {
        case "image": imageBody
        case "color": colorBody
        case "link": linkBody
        case "file": fileBody
        case "code":
            Text(item.text)
                .font(.system(size: 12, design: .monospaced))
                .lineSpacing(3)
                .foregroundStyle(Color.cp.labelPrimary)
                .padding(EdgeInsets(top: 10, leading: 12, bottom: 0, trailing: 12))
        default:
            Text(item.text)
                .font(.system(size: 13))
                .lineSpacing(2.5)
                .lineLimit(7)
                .foregroundStyle(Color.cp.labelPrimary)
                .padding(EdgeInsets(top: 10, leading: 12, bottom: 0, trailing: 12))
        }
    }

    @ViewBuilder private var imageBody: some View {
        if let url = store.blobURL(for: item), let thumb = CardInfo.thumbnail(url) {
            Image(nsImage: thumb).resizable().aspectRatio(contentMode: .fill)
                .frame(maxWidth: .infinity, maxHeight: .infinity).clipped()
        } else {
            Image(systemName: "photo").font(.system(size: 28)).foregroundStyle(Color.cp.labelTertiary)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var colorBody: some View {
        Text(item.text.trimmingCharacters(in: .whitespacesAndNewlines).uppercased())
            .font(.system(size: 15, weight: .medium, design: .monospaced))
            .foregroundStyle(color?.prefersLightText == false ? Color.black : Color.white)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(color.map { Color(nsColor: $0.nsColor) } ?? Color.cp.bgControl)
    }

    /// Sem prévia da página (desligada por padrão): a caixa mostra o domínio.
    private var linkBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(CardInfo.host(item.text) ?? "Link")
                .font(.system(size: 13, weight: .semibold))
                .foregroundStyle(Color.cp.labelPrimary)
                .lineLimit(2)
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .frame(height: 76)
                .background(
                    LinearGradient(colors: [Color.cp.kindLink.opacity(0.14), Color.cp.kindImage.opacity(0.12)],
                                   startPoint: .topLeading, endPoint: .bottomTrailing),
                    in: RoundedRectangle(cornerRadius: 10, style: .continuous))
            Text(item.text)
                .font(.system(size: 11))
                .foregroundStyle(Color.cp.kindLink)
                .lineLimit(3)
        }
        .padding(EdgeInsets(top: 10, leading: 12, bottom: 0, trailing: 12))
    }

    private var fileBody: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(item.filePaths.prefix(5), id: \.self) { path in
                HStack(spacing: 6) {
                    Image(systemName: "doc").font(.system(size: 12)).foregroundStyle(Color.cp.kindFile)
                    Text((path as NSString).lastPathComponent)
                        .font(.system(size: 12))
                        .foregroundStyle(Color.cp.labelPrimary)
                        .lineLimit(1).truncationMode(.middle)
                }
            }
            if item.filePaths.count > 5 {
                Text("e mais \(item.filePaths.count - 5)").font(.system(size: 11)).foregroundStyle(Color.cp.labelSecondary)
            }
        }
        .padding(EdgeInsets(top: 12, leading: 12, bottom: 0, trailing: 12))
    }

    // MARK: - Rodapé

    private var footer: some View {
        HStack(spacing: 6) {
            Text(CardInfo.footer(item, store: store))
                .font(.system(size: 10))
                .foregroundStyle(color.map { $0.prefersLightText ? Color.white.opacity(0.85) : Color.black.opacity(0.7) }
                                 ?? Color.cp.labelSecondary)
                .lineLimit(1)
            Spacer(minLength: 0)
            if item.isPinned {
                HStack(spacing: 3) {
                    ForEach(item.pinboards.sorted { $0.order < $1.order }.prefix(4), id: \.id) { pin in
                        Circle().fill(PinColor.of(pin.colorRaw)).frame(width: 7, height: 7)
                    }
                }
            }
            if let index {
                Text("\(Prefs.quickSymbol)\(index)")
                    .font(.system(size: 10, weight: .medium))
                    .foregroundStyle(Color.cp.labelSecondary)
                    .padding(EdgeInsets(top: 1, leading: 5, bottom: 1, trailing: 5))
                    .background(Color.cp.bgControl, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
            }
        }
        .padding(EdgeInsets(top: 6, leading: 12, bottom: 8, trailing: 12))
        .frame(height: 30)
        .background(color.map { Color(nsColor: $0.nsColor) } ?? Color.cp.bgCard)
    }
}

/// Cores dos pinboards (tokens pin/*).
enum PinColor {
    static func of(_ raw: String) -> Color {
        switch raw {
        case "red": Color.cp.pinRed
        case "orange": Color.cp.pinOrange
        case "yellow": Color.cp.pinYellow
        case "green": Color.cp.pinGreen
        case "blue": Color.cp.pinBlue
        case "purple": Color.cp.pinPurple
        case "pink": Color.cp.pinPink
        default: Color.cp.pinGray
        }
    }
}
