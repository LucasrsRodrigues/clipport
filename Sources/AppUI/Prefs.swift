import AppKit
import Carbon.HIToolbox
import ClipCore

/// Chaves e padrões dos Ajustes (Figma 07). Tudo salva na hora em UserDefaults.
enum Prefs {
    static let pasteMode = "pasteMode"                // "app" | "clipboard"
    static let moveToTop = "moveToTop"                // Bool, padrão true
    static let quickPasteModifier = "quickPasteMod"   // "command" | "option" | "control"
    static let soundOnCopy = "soundOnCopy"            // Bool, padrão false
    static let maxItemMB = "maxItemMB"                // 0 = sem limite; padrão 50
    static let shelfScreen = "shelfScreen"            // "cursor" | "main"
    static let showMenuBarIcon = "showMenuBarIcon"    // Bool, padrão true
    static let ignoreConcealed = "ignoreConcealed"    // Bool, padrão true
    static let ignoreTransient = "ignoreTransient"    // Bool, padrão true
    static let ignoredApps = "ignoredApps"            // [bundle id]
    static let stackSeparator = "stackSeparator"      // StackSeparator.rawValue
    static let didOnboard = "didOnboard"

    static func register() {
        UserDefaults.standard.register(defaults: [
            pasteMode: "app", moveToTop: true, quickPasteModifier: "command", soundOnCopy: false,
            maxItemMB: 50, shelfScreen: "cursor", showMenuBarIcon: true,
            ignoreConcealed: true, ignoreTransient: true,
            ignoredApps: PrivacyFilter.defaultIgnoredApps.sorted(),
            stackSeparator: StackSeparator.newline.rawValue,
        ])
    }

    private static var d: UserDefaults { .standard }
    static var pasteIntoApp: Bool { d.string(forKey: pasteMode) != "clipboard" }
    static var moveItemToTop: Bool { d.bool(forKey: moveToTop) }
    static var playSound: Bool { d.bool(forKey: soundOnCopy) }
    static var maxItemBytes: Int? {
        let mb = d.integer(forKey: maxItemMB)
        return mb > 0 ? mb * 1024 * 1024 : nil
    }
    static var quickModifier: NSEvent.ModifierFlags {
        switch d.string(forKey: quickPasteModifier) {
        case "option": .option
        case "control": .control
        default: .command
        }
    }
    static var quickSymbol: String {
        switch d.string(forKey: quickPasteModifier) {
        case "option": "⌥"
        case "control": "⌃"
        default: "⌘"
        }
    }
    static var filter: PrivacyFilter {
        var f = PrivacyFilter(ignoredBundleIDs: Set(d.stringArray(forKey: ignoredApps) ?? []))
        f.ignoreConcealed = d.bool(forKey: ignoreConcealed)
        f.ignoreTransient = d.bool(forKey: ignoreTransient)
        return f
    }
}

/// Atalhos globais editáveis (Figma 07c). Guardados como código da tecla + modificadores + rótulo.
enum Shortcut: String, CaseIterable {
    case shelf, stack, pasteAll

    var title: String {
        switch self {
        case .shelf: "Abrir Clipport"
        case .stack: "Abrir Pilha"
        case .pasteAll: "Colar tudo da Pilha"
        }
    }

    var hotKeyID: UInt32 {
        switch self {
        case .shelf: 1
        case .stack: 2
        case .pasteAll: 3
        }
    }

    var defaultCombo: GlobalHotKeys.Combo {
        switch self {
        case .shelf: .shelf
        case .stack: .stack
        case .pasteAll: .pasteAll
        }
    }

    private var key: String { "shortcut.\(rawValue)" }

    /// nil = desligado (⌫ no gravador).
    var combo: GlobalHotKeys.Combo? {
        let d = UserDefaults.standard
        if d.bool(forKey: key + ".off") { return nil }
        guard let code = d.object(forKey: key + ".code") as? Int, let mods = d.object(forKey: key + ".mods") as? Int else {
            return defaultCombo
        }
        return .init(keyCode: UInt32(code), modifiers: UInt32(mods))
    }

    var label: String {
        UserDefaults.standard.string(forKey: key + ".label") ?? defaultCombo.display(key: "V").replacingOccurrences(
            of: "V", with: self == .stack ? "C" : "V")
    }

    func save(_ combo: GlobalHotKeys.Combo?, label: String) {
        let d = UserDefaults.standard
        if let combo {
            d.set(false, forKey: key + ".off")
            d.set(Int(combo.keyCode), forKey: key + ".code")
            d.set(Int(combo.modifiers), forKey: key + ".mods")
            d.set(label, forKey: key + ".label")
        } else {
            d.set(true, forKey: key + ".off")
        }
        NotificationCenter.default.post(name: Shortcut.didChange, object: nil)
    }

    static let didChange = Notification.Name("app.clipport.shortcutsChanged")

    /// Nome da tecla para mostrar (letras, números e as especiais mais comuns).
    static func keyName(_ e: NSEvent) -> String {
        switch Int(e.keyCode) {
        case kVK_Space: return "Espaço"
        case kVK_Return: return "↩"
        case kVK_Tab: return "⇥"
        case kVK_LeftArrow: return "←"
        case kVK_RightArrow: return "→"
        case kVK_UpArrow: return "↑"
        case kVK_DownArrow: return "↓"
        default:
            return (e.charactersIgnoringModifiers ?? "?").uppercased()
        }
    }
}
