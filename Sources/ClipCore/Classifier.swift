import CryptoKit
import Foundation

/// Tipos de cartão do Figma (componente ClipCard).
public enum ClipKind: String, Sendable, Codable, CaseIterable {
    case text, link, code, color, image, file
}

public enum Classifier {
    public static func kind(of s: PasteboardSnapshot) -> ClipKind? {
        if !s.fileURLs.isEmpty { return .file }
        if let data = s.imageData, !data.isEmpty { return .image }
        guard let raw = s.string else { return nil }
        let text = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !text.isEmpty else { return nil }
        if isLink(text) { return .link }
        if isColor(text) { return .color }
        if looksLikeCode(raw) { return .code }
        return .text
    }

    /// Um único endereço, sem espaços: http(s), mailto ou ftp.
    static func isLink(_ text: String) -> Bool {
        guard !text.contains(where: \.isWhitespace),
              let url = URL(string: text), let scheme = url.scheme?.lowercased() else { return false }
        switch scheme {
        case "http", "https", "ftp": return url.host?.contains(".") == true || url.host == "localhost"
        case "mailto": return text.contains("@")
        default: return false
        }
    }

    /// #RGB, #RRGGBB, #RRGGBBAA, rgb()/rgba(), hsl()/hsla().
    static func isColor(_ text: String) -> Bool {
        let t = text.lowercased()
        if t.wholeMatch(of: /#(?:[0-9a-f]{3}|[0-9a-f]{6}|[0-9a-f]{8})/) != nil { return true }
        if t.wholeMatch(of: /(?:rgb|hsl)a?\(\s*[\d.%]+\s*,\s*[\d.%]+\s*,\s*[\d.%]+\s*(?:,\s*[\d.%]+\s*)?\)/) != nil { return true }
        return false
    }

    /// Heurística simples: pelo menos 2 linhas e metade delas com cara de código.
    static func looksLikeCode(_ text: String) -> Bool {
        let lines = text.split(separator: "\n", omittingEmptySubsequences: true)
        guard lines.count >= 2 else { return false }
        let markers = ["{", "}", ";", "=>", "->", "func ", "def ", "import ", "let ", "const ", "var ",
                       "return ", "class ", "</", "#include", "if (", "for (", "SELECT ", "console."]
        // Comandos de terminal: "./script", "$ cmd", "git push", "swift build -c release"…
        let shell = ["./", "$ ", "git ", "swift ", "npm ", "npx ", "yarn ", "pnpm ", "brew ", "cd ", "ls ", "sudo ",
                     "docker ", "make ", "cargo ", "go ", "python3 ", "pip ", "curl ", "xcodebuild ", "chmod "]
        let hits = lines.filter { line in
            line.hasPrefix("    ") || line.hasPrefix("\t") || markers.contains(where: { line.contains($0) })
                || shell.contains(where: { line.hasPrefix($0) })
        }.count
        return Double(hits) / Double(lines.count) >= 0.5
    }

    /// Hash do conteúdo, para não repetir o mesmo item quando a pessoa copia duas vezes.
    public static func contentHash(of s: PasteboardSnapshot, kind: ClipKind) -> String {
        var h = SHA256()
        h.update(data: Data(kind.rawValue.utf8))
        switch kind {
        case .file: s.fileURLs.forEach { h.update(data: Data($0.path.utf8)) }
        case .image: h.update(data: s.imageData ?? Data())
        default: h.update(data: Data((s.string ?? "").utf8))
        }
        return h.finalize().map { String(format: "%02x", $0) }.joined()
    }
}
