import Foundation

public struct FoldRegion: Sendable, Equatable {
    /// 行号从 1 起。
    public let openLine, closeLine: Int
    public let isObject: Bool
    public let count: Int

    public init(openLine: Int, closeLine: Int, isObject: Bool, count: Int) {
        self.openLine = openLine
        self.closeLine = closeLine
        self.isObject = isObject
        self.count = count
    }
}

public enum JSONStructure {
    /// 只返回跨行的容器，按开始位置排序。
    public static func foldRegions(of node: JSONNode, in text: String) -> [FoldRegion] {
        var lineStarts = [0]
        for (offset, unit) in text.utf16.enumerated() where unit == 0x0A {
            lineStarts.append(offset + 1)
        }
        func line(of offset: Int) -> Int {
            var low = 0, high = lineStarts.count
            while low < high {
                let mid = (low + high) / 2
                if lineStarts[mid] <= offset { low = mid + 1 } else { high = mid }
            }
            return low
        }
        var out: [FoldRegion] = []
        func visit(_ node: JSONNode) {
            let children: [JSONNode]
            let isObject: Bool
            switch node.kind {
            case .object(let m): children = m.map(\.value); isObject = true
            case .array(let a): children = a; isObject = false
            default: return
            }
            let open = line(of: node.range.lowerBound), close = line(of: node.range.upperBound - 1)
            if close > open {
                out.append(FoldRegion(openLine: open, closeLine: close, isObject: isObject, count: children.count))
            }
            children.forEach(visit)
        }
        visit(node)
        return out
    }

    /// 把带引号的原始写法解码成实际内容。
    public static func decodeString(_ raw: String) -> String? {
        guard raw.contains("\\") else { return String(raw.dropFirst().dropLast()) }
        return (try? JSONSerialization.jsonObject(with: Data(raw.utf8), options: .fragmentsAllowed)) as? String
    }

    /// 光标位置（UTF-16 偏移）所在节点的 JSONPath。
    public static func path(at offset: Int, in root: JSONNode) -> String {
        var out = "$"
        var node = root
        while true {
            switch node.kind {
            case .object(let members):
                guard let member = members.first(where: {
                    offset >= $0.keyRange.lowerBound && offset <= $0.value.range.upperBound
                }) else { return out }
                let key = decodeString(member.key) ?? String(member.key.dropFirst().dropLast())
                out += component(key)
                node = member.value
            case .array(let items):
                guard let index = items.firstIndex(where: {
                    offset >= $0.range.lowerBound && offset <= $0.range.upperBound
                }) else { return out }
                out += "[\(index)]"
                node = items[index]
            default:
                return out
            }
        }
    }

    private static func component(_ key: String) -> String {
        let plain = key.first.map { $0.isLetter || $0 == "_" || $0 == "$" } == true
            && key.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "$" }
        if plain { return ".\(key)" }
        let escaped = key.replacingOccurrences(of: "\\", with: "\\\\")
            .replacingOccurrences(of: "\"", with: "\\\"")
        return "[\"\(escaped)\"]"
    }
}
