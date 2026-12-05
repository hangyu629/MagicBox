/// 无损 JSON 解析器：保留键顺序、重复键和原始写法。用显式栈，深层嵌套不会撑爆调用栈。
public enum JSONParser {
    public static let maxDepth = 512

    public static func parse(_ text: String) throws(JSONParseError) -> JSONNode {
        var scanner = Scanner(units: Array(text.utf16))
        return try scanner.document()
    }
}

private enum Code {
    static let quote: UInt16 = 0x22, backslash: UInt16 = 0x5C, slash: UInt16 = 0x2F
    static let comma: UInt16 = 0x2C, colon: UInt16 = 0x3A, minus: UInt16 = 0x2D, plus: UInt16 = 0x2B, dot: UInt16 = 0x2E
    static let openBrace: UInt16 = 0x7B, closeBrace: UInt16 = 0x7D, openBracket: UInt16 = 0x5B, closeBracket: UInt16 = 0x5D
    static let zero: UInt16 = 0x30, nine: UInt16 = 0x39, lowerE: UInt16 = 0x65, upperE: UInt16 = 0x45
}

private struct Frame {
    let isObject: Bool
    let start: Int
    var members: [JSONMember] = []
    var items: [JSONNode] = []
    var key = ""
    var keyRange = 0..<0
}

private struct Scanner {
    let units: [UInt16]
    var i = 0

    mutating func document() throws(JSONParseError) -> JSONNode {
        if units.first == 0xFEFF { i = 1 }
        skipSpace()
        if i >= units.count { throw error(.empty) }
        let root = try value()
        skipSpace()
        if i < units.count { throw error(units[i] == Code.slash ? .comment : .extraContent) }
        return root
    }

    private mutating func value() throws(JSONParseError) -> JSONNode {
        var stack: [Frame] = []
        while true {
            // 读一个值；遇到非空容器则压栈后继续读它的第一个子值
            skipSpace()
            let c = try peek()
            var node: JSONNode
            if c == Code.openBrace || c == Code.openBracket {
                if stack.count >= JSONParser.maxDepth { throw error(.tooDeep) }
                let isObject = c == Code.openBrace
                let start = i
                i += 1
                skipSpace()
                if try peek() == (isObject ? Code.closeBrace : Code.closeBracket) {
                    i += 1
                    node = JSONNode(kind: isObject ? .object([]) : .array([]), range: start..<i)
                } else {
                    var frame = Frame(isObject: isObject, start: start)
                    if isObject { try key(into: &frame) }
                    stack.append(frame)
                    continue
                }
            } else {
                node = try scalar(c)
            }

            // 把值挂到父容器上，并处理其后的逗号或闭合符号
            while true {
                guard var frame = stack.popLast() else { return node }
                if frame.isObject {
                    frame.members.append(JSONMember(key: frame.key, keyRange: frame.keyRange, value: node))
                } else {
                    frame.items.append(node)
                }
                skipSpace()
                let next = try peek()
                let close = frame.isObject ? Code.closeBrace : Code.closeBracket
                if next == close {
                    i += 1
                    node = JSONNode(kind: frame.isObject ? .object(frame.members) : .array(frame.items),
                                    range: frame.start..<i)
                    continue
                }
                guard next == Code.comma else { throw error(next == Code.slash ? .comment : .unexpectedCharacter) }
                let commaAt = i
                i += 1
                skipSpace()
                if try peek() == close { throw error(.trailingComma, at: commaAt) }
                if frame.isObject { try key(into: &frame) }
                stack.append(frame)
                break
            }
        }
    }

    private mutating func key(into frame: inout Frame) throws(JSONParseError) {
        skipSpace()
        let c = try peek()
        guard c == Code.quote else { throw error(c == Code.slash ? .comment : .unexpectedCharacter) }
        let start = i
        frame.key = try string()
        frame.keyRange = start..<i
        skipSpace()
        let colon = try peek()
        guard colon == Code.colon else { throw error(colon == Code.slash ? .comment : .unexpectedCharacter) }
        i += 1
    }

    private mutating func scalar(_ c: UInt16) throws(JSONParseError) -> JSONNode {
        let start = i
        let kind: JSONNode.Kind
        if c == Code.quote {
            kind = .string(try string())
        } else if c == Code.minus || isDigit(c) {
            kind = .number(try number())
        } else if literal("true") {
            kind = .bool(true)
        } else if literal("false") {
            kind = .bool(false)
        } else if literal("null") {
            kind = .null
        } else {
            throw error(c == Code.slash ? .comment : .unexpectedCharacter)
        }
        return JSONNode(kind: kind, range: start..<i)
    }

    private mutating func literal(_ word: String) -> Bool {
        let w = Array(word.utf16)
        guard i + w.count <= units.count, units[i..<i + w.count].elementsEqual(w) else { return false }
        i += w.count
        return true
    }

    private mutating func string() throws(JSONParseError) -> String {
        let start = i
        i += 1
        while i < units.count {
            let c = units[i]
            if c == Code.quote {
                i += 1
                return slice(start)
            }
            if c < 0x20 {
                throw error(c == 0x0A || c == 0x0D ? .unterminatedString : .controlCharacterInString)
            }
            if c == Code.backslash {
                guard i + 1 < units.count else { break }
                let e = units[i + 1]
                if e == 0x75 { // u
                    guard i + 5 < units.count, units[(i + 2)...(i + 5)].allSatisfy(isHex) else { throw error(.invalidEscape) }
                    i += 6
                } else {
                    guard "\"\\/bfnrt".utf16.contains(e) else { throw error(.invalidEscape) }
                    i += 2
                }
                continue
            }
            i += 1
        }
        throw error(.unterminatedString, at: start)
    }

    private mutating func number() throws(JSONParseError) -> String {
        let start = i
        if units[i] == Code.minus { i += 1 }
        guard i < units.count, isDigit(units[i]) else { throw error(.invalidNumber, at: start) }
        if units[i] == Code.zero {
            i += 1
            if i < units.count, isDigit(units[i]) { throw error(.invalidNumber, at: start) }
        } else {
            digits()
        }
        if i < units.count, units[i] == Code.dot {
            i += 1
            guard digits() else { throw error(.invalidNumber, at: start) }
        }
        if i < units.count, units[i] == Code.lowerE || units[i] == Code.upperE {
            i += 1
            if i < units.count, units[i] == Code.plus || units[i] == Code.minus { i += 1 }
            guard digits() else { throw error(.invalidNumber, at: start) }
        }
        return slice(start)
    }

    @discardableResult
    private mutating func digits() -> Bool {
        let start = i
        while i < units.count, isDigit(units[i]) { i += 1 }
        return i > start
    }

    private func isDigit(_ c: UInt16) -> Bool { c >= Code.zero && c <= Code.nine }
    private func isHex(_ c: UInt16) -> Bool { isDigit(c) || (0x41...0x46).contains(c) || (0x61...0x66).contains(c) }
    private func slice(_ start: Int) -> String { String(decoding: units[start..<i], as: UTF16.self) }

    private mutating func skipSpace() {
        while i < units.count, units[i] == 0x20 || units[i] == 0x0A || units[i] == 0x0D || units[i] == 0x09 { i += 1 }
    }

    private func peek() throws(JSONParseError) -> UInt16 {
        guard i < units.count else { throw error(.unexpectedEnd) }
        return units[i]
    }

    private func error(_ reason: JSONParseError.Reason, at offset: Int? = nil) -> JSONParseError {
        let at = min(offset ?? i, units.count)
        var line = 1, lineStart = 0
        for k in 0..<at where units[k] == 0x0A {
            line += 1
            lineStart = k + 1
        }
        return JSONParseError(offset: at, line: line, column: at - lineStart + 1, reason: reason)
    }
}
