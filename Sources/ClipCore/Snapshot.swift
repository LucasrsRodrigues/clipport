import Foundation

/// O que estava no pasteboard numa mudança do `changeCount`. Puro (sem AppKit) para dar para testar.
public struct PasteboardSnapshot: Sendable, Equatable {
    public var changeCount: Int
    /// Tipos declarados no item, como UTI (ex.: "public.utf8-plain-text", "org.nspasteboard.ConcealedType").
    public var types: [String]
    public var string: String?
    public var fileURLs: [URL]
    /// PNG ou TIFF, quando o item é uma imagem.
    public var imageData: Data?
    /// App que estava na frente quando a cópia foi vista (melhor aproximação da origem).
    public var sourceBundleID: String?
    public var sourceAppName: String?

    public init(changeCount: Int, types: [String], string: String? = nil, fileURLs: [URL] = [],
                imageData: Data? = nil, sourceBundleID: String? = nil, sourceAppName: String? = nil) {
        self.changeCount = changeCount
        self.types = types
        self.string = string
        self.fileURLs = fileURLs
        self.imageData = imageData
        self.sourceBundleID = sourceBundleID
        self.sourceAppName = sourceAppName
    }

    public var isEmpty: Bool {
        (string?.isEmpty ?? true) && fileURLs.isEmpty && (imageData?.isEmpty ?? true)
    }
}
