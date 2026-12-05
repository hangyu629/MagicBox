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

public enum PathComponent: Sendable, Equatable {
    case key(String), index(Int)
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

    public static func path(_ components: [PathComponent]) -> String {
        components.reduce(into: "$") { out, component in
            switch component {
            case .index(let i):
                out += "[\(i)]"
            case .key(let k):
                let plain = k.first.map { $0.isLetter || $0 == "_" || $0 == "$" } == true
                    && k.allSatisfy { $0.isLetter || $0.isNumber || $0 == "_" || $0 == "$" }
                if plain {
                    out += ".\(k)"
                } else {
                    let escaped = k.replacingOccurrences(of: "\\", with: "\\\\")
                        .replacingOccurrences(of: "\"", with: "\\\"")
                    out += "[\"\(escaped)\"]"
                }
            }
        }
    }
}
