public enum JSONFormatter {
    public static func format(_ node: JSONNode, indent: Int) -> String {
        var out = ""
        write(node, into: &out, unit: String(repeating: " ", count: indent), depth: 0)
        return out
    }

    public static func minify(_ node: JSONNode) -> String {
        var out = ""
        write(node, into: &out, unit: nil, depth: 0)
        return out
    }

    /// 递归深度受 `JSONParser.maxDepth` 限制。unit 为 nil 时输出压缩形式。
    private static func write(_ node: JSONNode, into out: inout String, unit: String?, depth: Int) {
        func newline(_ level: Int) {
            guard let unit else { return }
            out += "\n"
            for _ in 0..<level { out += unit }
        }
        switch node.kind {
        case .object(let members):
            out += "{"
            for (n, m) in members.enumerated() {
                if n > 0 { out += "," }
                newline(depth + 1)
                out += m.key
                out += unit == nil ? ":" : ": "
                write(m.value, into: &out, unit: unit, depth: depth + 1)
            }
            if !members.isEmpty { newline(depth) }
            out += "}"
        case .array(let items):
            out += "["
            for (n, item) in items.enumerated() {
                if n > 0 { out += "," }
                newline(depth + 1)
                write(item, into: &out, unit: unit, depth: depth + 1)
            }
            if !items.isEmpty { newline(depth) }
            out += "]"
        case .string(let raw), .number(let raw):
            out += raw
        case .bool(let value):
            out += value ? "true" : "false"
        case .null:
            out += "null"
        }
    }
}
