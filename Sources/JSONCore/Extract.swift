import Foundation

public struct FieldMatch: Sendable {
    /// 如 `$.watch[0].msgs`。
    public let path: String
    /// 从键的开头到值的结尾，UTF-16 偏移。
    public let keyStart, end: Int
    public let node: JSONNode
}

public struct FieldSummary: Sendable {
    public struct Entry: Sendable, Identifiable {
        public enum Kind: Sendable { case string, number, bool, null, structure }
        public let kind: Kind
        /// 完整内容；字符串是解码后的文字，不带引号。
        public let text: String
        public var count: Int { locations.count }
        /// 每次出现所在的（开头, 结尾），按文档顺序。
        public fileprivate(set) var locations: [Range<Int>]
        /// 前几处的路径，最多 20 个。
        public fileprivate(set) var paths: [String]
        public var id: String { "\(kind)\(text)" }
    }

    public let matchCount: Int
    /// 按次数从多到少，次数相同按首次出现的先后。
    public let entries: [Entry]
}

/// 按字段名在整份 JSON 里找值，并汇总相同的值。
public enum FieldExtractor {
    private static let pathLimit = 20

    /// `query` 是字段名，或用点号连起来的路径后缀（`watch.msgs`），数组下标不参与匹配。
    public static func matches(in root: JSONNode, query: String, caseSensitive: Bool) -> [FieldMatch] {
        let wanted = query.split(separator: ".").map { String($0).trimmingCharacters(in: .whitespaces) }
        guard !wanted.isEmpty, wanted.allSatisfy({ !$0.isEmpty }) else { return [] }
        func same(_ a: String, _ b: String) -> Bool {
            caseSensitive ? a == b : a.caseInsensitiveCompare(b) == .orderedSame
        }

        struct Frame {
            let node: JSONNode
            let parent: Int
            let key: String?
            let index: Int?
            let keyStart: Int
        }
        var frames = [Frame(node: root, parent: -1, key: nil, index: nil, keyStart: 0)]
        var stack = [0]
        var found: [FieldMatch] = []

        func path(_ start: Int) -> String {
            var parts: [Frame] = []
            var at = start
            while at > 0 {
                parts.append(frames[at])
                at = frames[at].parent
            }
            return parts.reversed().reduce("$") { out, frame in
                if let key = frame.key { return out + JSONStructure.component(key) }
                return out + "[\(frame.index ?? 0)]"
            }
        }

        while let current = stack.popLast() {
            let frame = frames[current]
            if let key = frame.key, same(key, wanted[wanted.count - 1]) {
                // 往上逐个对照路径里更靠前的字段名
                var ok = true
                var up = frame.parent
                for name in wanted.dropLast().reversed() {
                    while up > 0, frames[up].key == nil { up = frames[up].parent }
                    guard up > 0, let ancestor = frames[up].key, same(ancestor, name) else { ok = false; break }
                    up = frames[up].parent
                }
                if ok {
                    found.append(FieldMatch(path: path(current), keyStart: frame.keyStart,
                                            end: frame.node.range.upperBound, node: frame.node))
                }
            }
            // 倒着入栈，出栈时才是文档顺序
            switch frame.node.kind {
            case .object(let members):
                let base = frames.count
                for member in members {
                    let key = JSONStructure.decodeString(member.key) ?? String(member.key.dropFirst().dropLast())
                    frames.append(Frame(node: member.value, parent: current, key: key, index: nil,
                                        keyStart: member.keyRange.lowerBound))
                }
                stack.append(contentsOf: (base..<frames.count).reversed())
            case .array(let items):
                let base = frames.count
                for (index, item) in items.enumerated() {
                    frames.append(Frame(node: item, parent: current, key: nil, index: index, keyStart: item.range.lowerBound))
                }
                stack.append(contentsOf: (base..<frames.count).reversed())
            default:
                break
            }
        }
        // 对象成员乱序入栈不影响：found 在出栈时记录，顺序即文档顺序
        return found
    }

    /// `flatten`：值是数组时按元素分别统计。
    public static func summary(of matches: [FieldMatch], flatten: Bool) -> FieldSummary {
        var entries: [FieldSummary.Entry] = []
        var position: [String: Int] = [:]
        func add(_ node: JSONNode, _ match: FieldMatch) {
            let (kind, text): (FieldSummary.Entry.Kind, String)
            switch node.kind {
            case .string(let raw): (kind, text) = (.string, JSONStructure.decodeString(raw) ?? raw)
            case .number(let raw): (kind, text) = (.number, raw)
            case .bool(let value): (kind, text) = (.bool, value ? "true" : "false")
            case .null: (kind, text) = (.null, "null")
            default: (kind, text) = (.structure, JSONFormatter.minify(node))
            }
            let id = "\(kind)\(text)"
            let slot = position[id] ?? { entries.append(.init(kind: kind, text: text, locations: [], paths: [])); position[id] = entries.count - 1; return entries.count - 1 }()
            entries[slot].locations.append(match.keyStart..<match.end)
            if entries[slot].paths.count < pathLimit { entries[slot].paths.append(match.path) }
        }
        for match in matches {
            if flatten, case .array(let items) = match.node.kind {
                items.forEach { add($0, match) }
            } else {
                add(match.node, match)
            }
        }
        let order = entries.enumerated().sorted { ($1.element.count, $0.offset) < ($0.element.count, $1.offset) }
        return FieldSummary(matchCount: matches.count, entries: order.map(\.element))
    }
}
