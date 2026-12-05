public struct JSONToken: Sendable, Equatable {
    public enum Kind: Sendable { case key, string, number, literal, punctuation }
    public let kind: Kind
    public let range: Range<Int>
}

/// 宽松的词法扫描，供高亮使用：内容非法时也尽量给出记号。
public enum JSONTokenizer {
    public static func tokens(in text: String) -> [JSONToken] {
        let u = Array(text.utf16)
        var out: [JSONToken] = []
        var i = 0

        func isWord(_ c: UInt16) -> Bool { (0x61...0x7A).contains(c) || (0x41...0x5A).contains(c) }
        func isNumber(_ c: UInt16) -> Bool { (0x30...0x39).contains(c) || "+-.eE".utf16.contains(c) }

        while i < u.count {
            let c = u[i]
            let start = i
            if c == 0x22 {
                i += 1
                while i < u.count, u[i] != 0x22, u[i] != 0x0A, u[i] != 0x0D {
                    i += u[i] == 0x5C ? 2 : 1
                }
                if i < u.count, u[i] == 0x22 { i += 1 }
                i = min(i, u.count)
                var j = i
                while j < u.count, u[j] == 0x20 || u[j] == 0x09 || u[j] == 0x0A || u[j] == 0x0D { j += 1 }
                let isKey = j < u.count && u[j] == 0x3A
                out.append(JSONToken(kind: isKey ? .key : .string, range: start..<i))
            } else if "{}[]:,".utf16.contains(c) {
                i += 1
                out.append(JSONToken(kind: .punctuation, range: start..<i))
            } else if c == 0x2D || (0x30...0x39).contains(c) {
                i += 1
                while i < u.count, isNumber(u[i]) { i += 1 }
                out.append(JSONToken(kind: .number, range: start..<i))
            } else if isWord(c) {
                while i < u.count, isWord(u[i]) { i += 1 }
                let word = String(decoding: u[start..<i], as: UTF16.self)
                if word == "true" || word == "false" || word == "null" {
                    out.append(JSONToken(kind: .literal, range: start..<i))
                }
            } else {
                i += 1
            }
        }
        return out
    }
}
