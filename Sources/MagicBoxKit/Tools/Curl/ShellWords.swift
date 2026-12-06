import Foundation

struct CurlError: Error, Equatable {
    let message: String
}

/// 把 shell 命令行切成词。只认引号与转义；管道、重定向、变量和命令替换一律拒绝，
/// 因为它们换成纯文本就不是原来的命令了。
enum ShellWords {
    static func split(_ text: String) throws -> [String] {
        let s = Array(text.unicodeScalars)
        var words: [String] = [], current = String.UnicodeScalarView(), inWord = false, i = 0
        func flush() {
            if inWord { words.append(String(current)) }
            current = .init()
            inWord = false
        }
        func at(_ k: Int) -> Unicode.Scalar? { k < s.count ? s[k] : nil }
        func startsVariable(_ k: Int) -> Bool {
            guard let c = at(k) else { return false }
            return c == "_" || c == "{" || c == "(" || c.properties.isAlphabetic || ("0"..."9").contains(c)
                || c == "@" || c == "*" || c == "?" || c == "#" || c == "!"
        }
        let refusal = CurlError(message: "不支持管道、重定向、多条命令、变量或命令替换，请先整理成单条 cURL")
        while i < s.count {
            let c = s[i]
            switch c {
            case " ", "\t", "\n", "\r":
                flush()
                i += 1
            case "\\":
                guard let next = at(i + 1) else { throw CurlError(message: "命令以反斜杠结尾") }
                if next == "\n" { i += 2 }
                else if next == "\r", at(i + 2) == "\n" { i += 3 }
                else { current.append(next); inWord = true; i += 2 }
            case "#" where !inWord:
                while i < s.count, s[i] != "\n" { i += 1 }
            case "'":
                guard let end = (i + 1..<s.count).first(where: { s[$0] == "'" }) else {
                    throw CurlError(message: "单引号没有闭合")
                }
                current.append(contentsOf: s[(i + 1)..<end])
                inWord = true
                i = end + 1
            case "\"":
                i += 1
                var closed = false
                while i < s.count {
                    let d = s[i]
                    if d == "\"" { closed = true; i += 1; break }
                    if d == "`" || (d == "$" && startsVariable(i + 1)) { throw refusal }
                    if d == "\\", let next = at(i + 1) {
                        if next == "\n" { i += 2; continue }
                        if "$`\"\\".unicodeScalars.contains(next) { current.append(next); i += 2; continue }
                    }
                    current.append(d)
                    i += 1
                }
                guard closed else { throw CurlError(message: "双引号没有闭合") }
                inWord = true
            case "$" where at(i + 1) == "'":
                i += 2
                var closed = false
                while i < s.count {
                    let d = s[i]
                    if d == "'" { closed = true; i += 1; break }
                    if d == "\\", i + 1 < s.count {
                        let (scalar, used) = try ansi(s, i + 1)
                        current.append(scalar)
                        i += 1 + used
                    } else {
                        current.append(d)
                        i += 1
                    }
                }
                guard closed else { throw CurlError(message: "$'…' 没有闭合") }
                inWord = true
            case "$":
                if startsVariable(i + 1) { throw refusal }
                current.append(c); inWord = true; i += 1
            case "|", ";", "&", ">", "<", "(", ")", "`":
                throw refusal
            default:
                current.append(c)
                inWord = true
                i += 1
            }
        }
        flush()
        return words
    }

    /// `$'…'` 里的转义。返回字符和消耗的长度（不含反斜杠）。
    private static func ansi(_ s: [Unicode.Scalar], _ k: Int) throws -> (Unicode.Scalar, Int) {
        let simple: [Unicode.Scalar: Unicode.Scalar] = ["n": "\n", "t": "\t", "r": "\r", "\\": "\\", "'": "'", "\"": "\"",
                                                        "a": "\u{07}", "b": "\u{08}", "e": "\u{1B}", "f": "\u{0C}", "v": "\u{0B}", "?": "?"]
        let c = s[k]
        if let value = simple[c] { return (value, 1) }
        func hex(_ maxDigits: Int) throws -> (Unicode.Scalar, Int) {
            let digits = s[(k + 1)...].prefix(maxDigits).prefix { $0.properties.isASCIIHexDigit }
            guard !digits.isEmpty, let value = UInt32(String(String.UnicodeScalarView(digits)), radix: 16),
                  let scalar = Unicode.Scalar(value) else { throw CurlError(message: "无法识别 $'…' 里的转义") }
            return (scalar, 1 + digits.count)
        }
        switch c {
        case "x": return try hex(2)
        case "u": return try hex(4)
        case "U": return try hex(8)
        case "0"..."7":
            let digits = s[k...].prefix(3).prefix { ("0"..."7").contains($0) }
            if let value = UInt32(String(String.UnicodeScalarView(digits)), radix: 8), let scalar = Unicode.Scalar(value) {
                return (scalar, digits.count)
            }
        default: break
        }
        throw CurlError(message: "无法识别 $'…' 里的转义 \\\(c)")
    }
}
