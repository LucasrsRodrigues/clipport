import AppKit
import ImageIO
import Store

/// Textos e imagens que o cartão mostra (Figma 01 [5]), calculados a partir do item.
@MainActor
enum CardInfo {
    static func title(_ item: ClipItem) -> String {
        if let t = item.title, !t.isEmpty { return t }
        switch item.kindRaw {
        case "link": return "Link"
        case "image": return "Imagem"
        case "color": return "Cor"
        case "code": return "Código"
        case "file": return item.filePaths.count == 1 ? "1 arquivo" : "\(item.filePaths.count) arquivos"
        default: return "Texto"
        }
    }

    /// "agora · Notas", "há 4 min · Safari".
    static func meta(_ item: ClipItem, now: Date = Date()) -> String {
        let when = relative(item.lastUsedAt, now: now)
        guard let app = item.sourceAppName, !app.isEmpty else { return when }
        return "\(when) · \(app)"
    }

    static func relative(_ date: Date, now: Date = Date()) -> String {
        let s = max(0, now.timeIntervalSince(date))
        switch s {
        case ..<60: return "agora"
        case ..<3600: return "há \(Int(s / 60)) min"
        case ..<86_400: return "há \(Int(s / 3600)) h"
        case ..<172_800: return "ontem"
        default: return "há \(Int(s / 86_400)) dias"
        }
    }

    static func footer(_ item: ClipItem, store: ClipStore) -> String {
        switch item.kindRaw {
        case "link": return host(item.text) ?? item.text
        case "color": return ColorValue(item.text).map { "RGB \($0.r) \($0.g) \($0.b)" } ?? ""
        case "image":
            guard let url = store.blobURL(for: item), let size = imageSize(url) else { return "Imagem" }
            return "\(size.w) × \(size.h) · \(url.pathExtension.uppercased())"
        case "code":
            let n = item.text.split(separator: "\n", omittingEmptySubsequences: false).count
            return n == 1 ? "1 linha" : "\(n) linhas"
        case "file":
            let bytes = item.filePaths.reduce(Int64(0)) { sum, path in
                let size = (try? FileManager.default.attributesOfItem(atPath: path)[.size] as? Int64) ?? 0
                return sum + size
            }
            return ByteCountFormatter.string(fromByteCount: bytes, countStyle: .file)
        default:
            let n = item.text.count
            return n == 1 ? "1 caractere" : "\(n.formatted()) caracteres"
        }
    }

    static func host(_ text: String) -> String? {
        guard let h = URL(string: text.trimmingCharacters(in: .whitespacesAndNewlines))?.host() else { return nil }
        return h.hasPrefix("www.") ? String(h.dropFirst(4)) : h
    }

    // MARK: - Ícone do app de origem

    private static var appIcons: [String: NSImage] = [:]

    static func appIcon(_ bundleID: String?) -> NSImage? {
        guard let bundleID else { return nil }
        if let cached = appIcons[bundleID] { return cached }
        guard let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleID) else { return nil }
        let icon = NSWorkspace.shared.icon(forFile: url.path)
        appIcons[bundleID] = icon
        return icon
    }

    // MARK: - Imagens

    private static let thumbs = NSCache<NSString, NSImage>()

    /// Miniatura reduzida no disco (não carrega a imagem inteira para desenhar o cartão).
    static func thumbnail(_ url: URL, maxPixels: Int = 480) -> NSImage? {
        let key = url.lastPathComponent as NSString
        if let cached = thumbs.object(forKey: key) { return cached }
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixels,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        let image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        thumbs.setObject(image, forKey: key)
        return image
    }

    static func imageSize(_ url: URL) -> (w: Int, h: Int)? {
        guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any],
              let w = props[kCGImagePropertyPixelWidth] as? Int,
              let h = props[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return (w, h)
    }
}

/// Cor copiada em #hex ou rgb(): só o que o cartão precisa para a amostra.
struct ColorValue {
    let r: Int, g: Int, b: Int, a: Double

    init?(_ text: String) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if t.hasPrefix("#") {
            var hex = String(t.dropFirst())
            if hex.count == 3 || hex.count == 4 { hex = hex.map { "\($0)\($0)" }.joined() }
            guard hex.count == 6 || hex.count == 8, let v = UInt64(hex, radix: 16) else { return nil }
            if hex.count == 8 {
                (r, g, b, a) = (Int(v >> 24 & 0xFF), Int(v >> 16 & 0xFF), Int(v >> 8 & 0xFF), Double(v & 0xFF) / 255)
            } else {
                (r, g, b, a) = (Int(v >> 16 & 0xFF), Int(v >> 8 & 0xFF), Int(v & 0xFF), 1)
            }
        } else if t.hasPrefix("rgb") {
            let nums = t.split(whereSeparator: { !"0123456789.".contains($0) }).compactMap { Double($0) }
            guard nums.count >= 3 else { return nil }
            (r, g, b) = (Int(nums[0]), Int(nums[1]), Int(nums[2]))
            a = nums.count > 3 ? nums[3] : 1
        } else {
            return nil
        }
    }

    var nsColor: NSColor {
        NSColor(srgbRed: CGFloat(r) / 255, green: CGFloat(g) / 255, blue: CGFloat(b) / 255, alpha: a)
    }

    /// Texto branco em cores escuras, preto nas claras.
    var prefersLightText: Bool {
        (0.299 * Double(r) + 0.587 * Double(g) + 0.114 * Double(b)) / 255 < 0.62
    }
}
