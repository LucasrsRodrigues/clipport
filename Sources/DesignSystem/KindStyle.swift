import AppKit
import SwiftUI

/// Ícone e cor de cada tipo de item (Figma, componente ClipCard e ícones da página 07).
/// Recebe o nome cru do tipo para o DesignSystem não depender do ClipCore.
public struct KindStyle: Sendable {
    public let symbol: String
    public let label: String
    let nsColor: @Sendable () -> NSColor

    public var color: Color { Color(nsColor: nsColor()) }
    public var appKitColor: NSColor { nsColor() }

    public static func of(_ kind: String) -> KindStyle {
        switch kind {
        case "link": KindStyle(symbol: "link", label: "Link", nsColor: { NSColor.cp.kindLink })
        case "image": KindStyle(symbol: "photo", label: "Imagem", nsColor: { NSColor.cp.kindImage })
        case "color": KindStyle(symbol: "drop", label: "Cor", nsColor: { NSColor.cp.kindColor })
        case "file": KindStyle(symbol: "doc", label: "Arquivo", nsColor: { NSColor.cp.kindFile })
        case "code": KindStyle(symbol: "chevron.left.forwardslash.chevron.right", label: "Código", nsColor: { NSColor.cp.kindCode })
        default: KindStyle(symbol: "text.alignleft", label: "Texto", nsColor: { NSColor.cp.kindText })
        }
    }

    /// Símbolo colorido para itens de NSMenu (16 pt, cor do tipo).
    @MainActor public func menuImage() -> NSImage? {
        let config = NSImage.SymbolConfiguration(pointSize: 13, weight: .regular)
            .applying(NSImage.SymbolConfiguration(paletteColors: [appKitColor]))
        return NSImage(systemSymbolName: symbol, accessibilityDescription: label)?.withSymbolConfiguration(config)
    }
}
