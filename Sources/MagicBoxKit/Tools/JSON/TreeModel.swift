import Foundation
import JSONCore

struct TreeRow: Identifiable, Equatable {
    /// 由各级子节点序号组成，重复键也不会撞。
    let id: String
    let depth: Int
    let label: String
    let preview: String
    let path: String
    let isExpandable: Bool
}

/// 只为可见节点生成行。
struct TreeModel {
    private static let autoExpandChildren = 200
    private static let autoExpandRows = 2000

    private let root: JSONNode
    private var expanded: Set<String> = []
    private(set) var rows: [TreeRow] = []

    init(root: JSONNode) {
        self.root = root
        // 逐层默认展开，直到行数够多为止
        var queue = [("r", root)]
        var total = 1, next = 0
        while next < queue.count {
            let (id, node) = queue[next]
            next += 1
            let children = Self.children(of: node)
            guard !children.isEmpty, children.count <= Self.autoExpandChildren,
                  total + children.count <= Self.autoExpandRows else { continue }
            expanded.insert(id)
            total += children.count
            queue += children.enumerated().map { ("\(id).\($0.offset)", $0.element.1) }
        }
        rebuild()
    }

    func isExpanded(_ id: String) -> Bool { expanded.contains(id) }

    mutating func toggle(_ id: String) {
        if expanded.remove(id) == nil { expanded.insert(id) }
        rebuild()
    }

    func valueText(_ id: String) -> String? {
        var node = root
        for part in id.split(separator: ".").dropFirst() {
            let children = Self.children(of: node)
            guard let n = Int(part), children.indices.contains(n) else { return nil }
            node = children[n].1
        }
        return JSONFormatter.format(node, indent: 2)
    }

    private mutating func rebuild() {
        var out: [TreeRow] = []
        func visit(_ node: JSONNode, id: String, label: String, path: [PathComponent], depth: Int) {
            let preview: String
            var expandable = false
            switch node.kind {
            case .object(let m): preview = "{\(m.count)}"; expandable = !m.isEmpty
            case .array(let a): preview = "[\(a.count)]"; expandable = !a.isEmpty
            case .string(let raw), .number(let raw): preview = raw.count > 200 ? raw.prefix(200) + "…" : raw
            case .bool(let value): preview = value ? "true" : "false"
            case .null: preview = "null"
            }
            out.append(TreeRow(id: id, depth: depth, label: label, preview: preview,
                               path: JSONStructure.path(path), isExpandable: expandable))
            guard expanded.contains(id) else { return }
            for (n, (component, child)) in Self.children(of: node).enumerated() {
                let name = switch component {
                case .key(let k): k
                case .index(let i): String(i)
                }
                visit(child, id: "\(id).\(n)", label: name, path: path + [component], depth: depth + 1)
            }
        }
        visit(root, id: "r", label: "root", path: [], depth: 0)
        rows = out
    }

    private static func children(of node: JSONNode) -> [(PathComponent, JSONNode)] {
        switch node.kind {
        case .object(let members): members.map { (.key(decode($0.key)), $0.value) }
        case .array(let items): items.enumerated().map { (.index($0.offset), $0.element) }
        default: []
        }
    }

    private static func decode(_ raw: String) -> String {
        guard raw.contains("\\") else { return String(raw.dropFirst().dropLast()) }
        let value = try? JSONSerialization.jsonObject(with: Data(raw.utf8), options: .fragmentsAllowed)
        return value as? String ?? String(raw.dropFirst().dropLast())
    }
}
