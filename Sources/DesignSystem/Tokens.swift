import AppKit
import SwiftUI

// GERADO a partir das variáveis do Figma (Clipport — Design, página 07, coleções Color e Dimension).
// Code syntax do Figma: color/bg/card → Color.cp.bgCard · radius/card → CP.radiusCard.
// As cores são NSColor dinâmicos: claro/escuro seguem a aparência sozinhos, no SwiftUI e no AppKit.

extension NSColor {
    /// Cor com variante clara e escura (hex sRGB + alfa).
    static func cp(_ light: UInt32, _ lightAlpha: CGFloat = 1, dark: UInt32, _ darkAlpha: CGFloat = 1) -> NSColor {
        NSColor(name: nil) { appearance in
            let isDark = appearance.bestMatch(from: [.darkAqua, .vibrantDark, .accessibilityHighContrastDarkAqua]) != nil
            let (hex, alpha) = isDark ? (dark, darkAlpha) : (light, lightAlpha)
            return NSColor(srgbRed: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
                           blue: CGFloat(hex & 0xFF) / 255, alpha: alpha)
        }
    }

    public static let cp = CPNSPalette()
}

extension Color {
    public static let cp = CPPalette()

    public init(hex: UInt32, alpha: Double = 1) {
        self.init(.sRGB, red: Double((hex >> 16) & 0xFF) / 255, green: Double((hex >> 8) & 0xFF) / 255,
                  blue: Double(hex & 0xFF) / 255, opacity: alpha)
    }
}

/// Cores do Figma para o AppKit (ícones do menu, status item).
public struct CPNSPalette: @unchecked Sendable {
    /// `bg/window`
    public let bgWindow = NSColor.cp(0xF5F5F7, 1, dark: 0x1C1C1E, 1)
    /// `bg/shelf`
    public let bgShelf = NSColor.cp(0xECECEF, 0.95, dark: 0x232326, 0.95)
    /// `bg/card`
    public let bgCard = NSColor.cp(0xFFFFFF, 1, dark: 0x2C2C2E, 1)
    /// `bg/card-header`
    public let bgCardHeader = NSColor.cp(0xF7F7F9, 1, dark: 0x333336, 1)
    /// `bg/control`
    public let bgControl = NSColor.cp(0x000000, 0.06, dark: 0xFFFFFF, 0.08)
    /// `bg/hover`
    public let bgHover = NSColor.cp(0x000000, 0.04, dark: 0xFFFFFF, 0.06)
    /// `bg/selected`
    public let bgSelected = NSColor.cp(0xDB2777, 0.12, dark: 0xF472B6, 0.16)
    /// `bg/sidebar`
    public let bgSidebar = NSColor.cp(0xE9E9EC, 0.80, dark: 0x262628, 0.80)
    /// `label/primary`
    public let labelPrimary = NSColor.cp(0x1D1D1F, 1, dark: 0xF5F5F7, 1)
    /// `label/secondary`
    public let labelSecondary = NSColor.cp(0x6E6E73, 1, dark: 0xAEAEB2, 1)
    /// `label/tertiary`
    public let labelTertiary = NSColor.cp(0xA1A1A6, 1, dark: 0x6E6E73, 1)
    /// `label/on-accent`
    public let labelOnAccent = NSColor.cp(0xFFFFFF, 1, dark: 0xFFFFFF, 1)
    /// `separator`
    public let separator = NSColor.cp(0x000000, 0.10, dark: 0xFFFFFF, 0.10)
    /// `border/card`
    public let borderCard = NSColor.cp(0x000000, 0.08, dark: 0xFFFFFF, 0.08)
    /// `accent`
    public let accent = NSColor.cp(0xDB2777, 1, dark: 0xF472B6, 1)
    /// `accent/soft`
    public let accentSoft = NSColor.cp(0xFCE7F3, 1, dark: 0x500724, 1)
    /// `focus/ring`
    public let focusRing = NSColor.cp(0xDB2777, 1, dark: 0xF472B6, 1)
    /// `kind/text`
    public let kindText = NSColor.cp(0x64748B, 1, dark: 0x94A3B8, 1)
    /// `kind/link`
    public let kindLink = NSColor.cp(0x2563EB, 1, dark: 0x60A5FA, 1)
    /// `kind/image`
    public let kindImage = NSColor.cp(0x7C3AED, 1, dark: 0xA78BFA, 1)
    /// `kind/color`
    public let kindColor = NSColor.cp(0xEA580C, 1, dark: 0xFB923C, 1)
    /// `kind/file`
    public let kindFile = NSColor.cp(0x0891B2, 1, dark: 0x22D3EE, 1)
    /// `kind/code`
    public let kindCode = NSColor.cp(0x059669, 1, dark: 0x34D399, 1)
    /// `pin/red`
    public let pinRed = NSColor.cp(0xEF4444, 1, dark: 0xF87171, 1)
    /// `pin/orange`
    public let pinOrange = NSColor.cp(0xF97316, 1, dark: 0xFB923C, 1)
    /// `pin/yellow`
    public let pinYellow = NSColor.cp(0xEAB308, 1, dark: 0xFACC15, 1)
    /// `pin/green`
    public let pinGreen = NSColor.cp(0x22C55E, 1, dark: 0x4ADE80, 1)
    /// `pin/blue`
    public let pinBlue = NSColor.cp(0x3B82F6, 1, dark: 0x60A5FA, 1)
    /// `pin/purple`
    public let pinPurple = NSColor.cp(0xA855F7, 1, dark: 0xC084FC, 1)
    /// `pin/pink`
    public let pinPink = NSColor.cp(0xEC4899, 1, dark: 0xF472B6, 1)
    /// `pin/gray`
    public let pinGray = NSColor.cp(0x8E8E93, 1, dark: 0x98989D, 1)
    /// `status/danger`
    public let statusDanger = NSColor.cp(0xDC2626, 1, dark: 0xF87171, 1)
    /// `status/warning`
    public let statusWarning = NSColor.cp(0xD97706, 1, dark: 0xFBBF24, 1)
    /// `status/success`
    public let statusSuccess = NSColor.cp(0x16A34A, 1, dark: 0x4ADE80, 1)
    /// `status/paused`
    public let statusPaused = NSColor.cp(0xD97706, 1, dark: 0xFBBF24, 1)
}

/// As mesmas cores para o SwiftUI.
public struct CPPalette: Sendable {
    public var bgWindow: Color { Color(nsColor: NSColor.cp.bgWindow) }
    public var bgShelf: Color { Color(nsColor: NSColor.cp.bgShelf) }
    public var bgCard: Color { Color(nsColor: NSColor.cp.bgCard) }
    public var bgCardHeader: Color { Color(nsColor: NSColor.cp.bgCardHeader) }
    public var bgControl: Color { Color(nsColor: NSColor.cp.bgControl) }
    public var bgHover: Color { Color(nsColor: NSColor.cp.bgHover) }
    public var bgSelected: Color { Color(nsColor: NSColor.cp.bgSelected) }
    public var bgSidebar: Color { Color(nsColor: NSColor.cp.bgSidebar) }
    public var labelPrimary: Color { Color(nsColor: NSColor.cp.labelPrimary) }
    public var labelSecondary: Color { Color(nsColor: NSColor.cp.labelSecondary) }
    public var labelTertiary: Color { Color(nsColor: NSColor.cp.labelTertiary) }
    public var labelOnAccent: Color { Color(nsColor: NSColor.cp.labelOnAccent) }
    public var separator: Color { Color(nsColor: NSColor.cp.separator) }
    public var borderCard: Color { Color(nsColor: NSColor.cp.borderCard) }
    public var accent: Color { Color(nsColor: NSColor.cp.accent) }
    public var accentSoft: Color { Color(nsColor: NSColor.cp.accentSoft) }
    public var focusRing: Color { Color(nsColor: NSColor.cp.focusRing) }
    public var kindText: Color { Color(nsColor: NSColor.cp.kindText) }
    public var kindLink: Color { Color(nsColor: NSColor.cp.kindLink) }
    public var kindImage: Color { Color(nsColor: NSColor.cp.kindImage) }
    public var kindColor: Color { Color(nsColor: NSColor.cp.kindColor) }
    public var kindFile: Color { Color(nsColor: NSColor.cp.kindFile) }
    public var kindCode: Color { Color(nsColor: NSColor.cp.kindCode) }
    public var pinRed: Color { Color(nsColor: NSColor.cp.pinRed) }
    public var pinOrange: Color { Color(nsColor: NSColor.cp.pinOrange) }
    public var pinYellow: Color { Color(nsColor: NSColor.cp.pinYellow) }
    public var pinGreen: Color { Color(nsColor: NSColor.cp.pinGreen) }
    public var pinBlue: Color { Color(nsColor: NSColor.cp.pinBlue) }
    public var pinPurple: Color { Color(nsColor: NSColor.cp.pinPurple) }
    public var pinPink: Color { Color(nsColor: NSColor.cp.pinPink) }
    public var pinGray: Color { Color(nsColor: NSColor.cp.pinGray) }
    public var statusDanger: Color { Color(nsColor: NSColor.cp.statusDanger) }
    public var statusWarning: Color { Color(nsColor: NSColor.cp.statusWarning) }
    public var statusSuccess: Color { Color(nsColor: NSColor.cp.statusSuccess) }
    public var statusPaused: Color { Color(nsColor: NSColor.cp.statusPaused) }
}

/// Medidas do Figma (coleção Dimension).
public enum CP {
    public static let radiusControl: CGFloat = 6
    public static let radiusField: CGFloat = 8
    public static let radiusCard: CGFloat = 14
    public static let radiusPanel: CGFloat = 20
    public static let radiusChip: CGFloat = 999
    public static let space2xs: CGFloat = 2
    public static let spaceXs: CGFloat = 4
    public static let spaceSm: CGFloat = 8
    public static let spaceMd: CGFloat = 12
    public static let spaceLg: CGFloat = 16
    public static let spaceXl: CGFloat = 24
    public static let space2xl: CGFloat = 32
    public static let sizeCardW: CGFloat = 220
    public static let sizeCardH: CGFloat = 240
    public static let sizeShelfH: CGFloat = 316
    public static let strokeHairline: CGFloat = 1
    public static let strokeFocus: CGFloat = 3
}
