import AppKit
import SwiftUI

/// Tokens de movimento (Figma, página 08 — "Tokens de movimento"). Com "Reduzir movimento"
/// ligado, tudo vira um fade de 0,12 s.
public enum Motion {
    public static var reduceMotion: Bool { NSWorkspace.shared.accessibilityDisplayShouldReduceMotion }

    private static func pick(_ a: Animation) -> Animation { reduceMotion ? .easeInOut(duration: 0.12) : a }

    public static var shelfIn: Animation { pick(.spring(response: 0.32, dampingFraction: 0.86)) }
    public static var shelfOut: Animation { pick(.easeIn(duration: 0.16)) }
    public static var select: Animation { pick(.easeOut(duration: 0.12)) }
    public static var cardInsert: Animation { pick(.spring(response: 0.3, dampingFraction: 0.8)) }
    public static var tabSwitch: Animation { pick(.easeInOut(duration: 0.18)) }
    public static var popover: Animation { pick(.easeOut(duration: 0.18)) }
    public static var quickLook: Animation { pick(.spring(response: 0.3, dampingFraction: 0.85)) }
    public static var stackAdvance: Animation { pick(.spring(response: 0.3, dampingFraction: 0.9)) }
    public static var toastIn: Animation { pick(.easeOut(duration: 0.18)) }
    public static var toastOut: Animation { pick(.easeIn(duration: 0.2)) }
    public static let toastHold: Duration = .seconds(1.6)

    /// Pulso do ícone da barra ao copiar: escala 1 → 0,85 → 1 em 0,24 s.
    public static let statusPulseDuration: CFTimeInterval = 0.24
    public static let statusPulseScale: CGFloat = 0.85
}
