import Foundation

/// Fila da Pilha (Figma 04): o primeiro é o próximo a colar. Puro, para dar para testar.
public struct PasteStack<Element: Identifiable> {
    public private(set) var items: [Element] = []

    public init(_ items: [Element] = []) {
        self.items = items
    }

    public var isEmpty: Bool { items.isEmpty }
    public var count: Int { items.count }
    public var next: Element? { items.first }

    /// Tudo o que for copiado com a Pilha aberta entra no fim.
    public mutating func append(_ e: Element) {
        items.append(e)
    }

    /// ⌘V colou o primeiro: ele sai e o próximo sobe.
    @discardableResult
    public mutating func advance() -> Element? {
        items.isEmpty ? nil : items.removeFirst()
    }

    public mutating func reverse() {
        items.reverse()
    }

    public mutating func remove(id: Element.ID) {
        items.removeAll { $0.id == id }
    }

    /// Arrastar pela alça (mesma convenção do `onMove` do SwiftUI).
    public mutating func move(from source: IndexSet, to destination: Int) {
        let moving = source.sorted().map { items[$0] }
        var rest = items.enumerated().filter { !source.contains($0.offset) }.map(\.element)
        let before = source.filter { $0 < destination }.count
        rest.insert(contentsOf: moving, at: min(max(destination - before, 0), rest.count))
        items = rest
    }

    public mutating func removeAll() {
        items.removeAll()
    }
}

/// Separador do "Colar tudo" (Ajustes → Avançado).
public enum StackSeparator: String, CaseIterable, Sendable {
    case newline, tab, none

    public var string: String {
        switch self {
        case .newline: "\n"
        case .tab: "\t"
        case .none: ""
        }
    }
}
