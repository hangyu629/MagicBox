/// 字符串里嵌着的 JSON。
public enum JSONNested {
    /// 字符串内容本身是非空对象或数组时返回解析结果。
    public static func parse(_ node: JSONNode) -> JSONNode? {
        guard case .string(let raw) = node.kind else { return nil }
        // 先看开头，避免解码每个长字符串
        var head = raw.dropFirst()
        while let first = head.first {
            if first == " " { head = head.dropFirst() }
            else if ["\\n", "\\t", "\\r"].contains(String(head.prefix(2))) { head = head.dropFirst(2) }
            else { break }
        }
        guard head.first == "{" || head.first == "[",
              let content = JSONStructure.decodeString(raw),
              let inner = try? JSONParser.parse(content) else { return nil }
        switch inner.kind {
        case .object(let members) where !members.isEmpty: return inner
        case .array(let items) where !items.isEmpty: return inner
        default: return nil
        }
    }

    /// 格式化并把嵌套 JSON 全部展开。
    public static func format(_ node: JSONNode, indent: Int) -> String {
        JSONFormatter.format(expand(node) ?? node, indent: indent)
    }

    /// 把所有嵌套字符串换成实际结构（含多层）。没有可展开的返回 nil。
    /// 结果只用于重新输出文本，其中的 range 没有意义。
    public static func expand(_ node: JSONNode) -> JSONNode? {
        switch node.kind {
        case .string:
            guard let inner = parse(node) else { return nil }
            return expand(inner) ?? inner
        case .object(let members):
            var changed = false
            let out = members.map { member in
                guard let value = expand(member.value) else { return member }
                changed = true
                return JSONMember(key: member.key, keyRange: member.keyRange, value: value)
            }
            return changed ? JSONNode(kind: .object(out), range: node.range) : nil
        case .array(let items):
            var changed = false
            let out = items.map { item in
                guard let value = expand(item) else { return item }
                changed = true
                return value
            }
            return changed ? JSONNode(kind: .array(out), range: node.range) : nil
        default:
            return nil
        }
    }
}
