import Foundation
import SwiftData

/// Um item do histórico. Texto pequeno fica aqui; imagem e conteúdo grande ficam em `blobs/`.
@Model
public final class ClipItem {
    @Attribute(.unique) public var id: UUID
    public var kindRaw: String
    /// Texto do item (ou caminho do arquivo, ou nome da imagem) para mostrar e buscar.
    public var text: String
    /// Título opcional (renomear, Onda 3).
    public var title: String?
    public var sourceBundleID: String?
    public var sourceAppName: String?
    public var createdAt: Date
    /// Última vez copiado ou colado: ordena o histórico.
    public var lastUsedAt: Date
    public var contentHash: String
    /// Nome do arquivo em blobs/ (imagens).
    public var blobName: String?
    /// Caminhos dos arquivos copiados (tipo arquivo).
    public var filePaths: [String]
    public var byteSize: Int
    public var pinboard: Pinboard?

    public init(id: UUID = UUID(), kindRaw: String, text: String, sourceBundleID: String?, sourceAppName: String?,
                date: Date, contentHash: String, blobName: String? = nil, filePaths: [String] = [], byteSize: Int) {
        self.id = id
        self.kindRaw = kindRaw
        self.text = text
        self.sourceBundleID = sourceBundleID
        self.sourceAppName = sourceAppName
        self.createdAt = date
        self.lastUsedAt = date
        self.contentHash = contentHash
        self.blobName = blobName
        self.filePaths = filePaths
        self.byteSize = byteSize
    }
}

/// Lista fixa de itens (Figma, seção 03 Pinboards). Itens num pinboard não expiram.
@Model
public final class Pinboard {
    @Attribute(.unique) public var id: UUID
    public var name: String
    /// Uma das 8 cores do Figma (pin/red … pin/gray).
    public var colorRaw: String
    public var order: Int
    @Relationship(deleteRule: .nullify, inverse: \ClipItem.pinboard) public var items: [ClipItem]

    public init(name: String, colorRaw: String, order: Int) {
        self.id = UUID()
        self.name = name
        self.colorRaw = colorRaw
        self.order = order
        self.items = []
    }
}

/// Quanto tempo o histórico guarda (regra do protótipo Clipe: 1 mês de padrão).
public enum Retention: String, CaseIterable, Sendable {
    case day, week, month, year, forever

    public var interval: TimeInterval? {
        switch self {
        case .day: 86_400
        case .week: 7 * 86_400
        case .month: 30 * 86_400
        case .year: 365 * 86_400
        case .forever: nil
        }
    }
}
