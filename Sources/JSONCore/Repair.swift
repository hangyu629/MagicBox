/// 修复常见的日志损坏：字符串里嵌着一段 JSON，里层引号却丢了反斜杠。
/// 靠推断，所以只在整段和每个嵌套内容都能通过校验时给结果。
public enum JSONRepair {
    private static let maxFailures = 100

    /// 可提供给用户的修复结果。
    public static func suggestion(_ text: String) -> String? {
        escapeNestedQuotes(text) ?? unescapeWhole(text)
    }

    /// 整段 JSON 被当作字符串转义过、又丢了外层引号：`{\"a\":1}`。
    private static func unescapeWhole(_ text: String) -> String? {
        let trimmed = String(text.drop(while: \.isWhitespace).reversed().drop(while: \.isWhitespace).reversed())
        guard trimmed.first == "{" || trimmed.first == "[",
              trimmed.drop(while: { $0.isWhitespace || $0 == "{" || $0 == "[" }).first == "\\",
              let content = JSONStructure.decodeString("\"" + trimmed + "\""),
              (try? JSONParser.parse(content)) != nil else { return nil }
        return content
    }

    public static func escapeNestedQuotes(_ text: String) -> String? {
        let units = Array(text.utf16)
        var out: [UInt16] = []
        out.reserveCapacity(units.count)
        var i = 0, failures = 0, changed = false, inString = false
        while i < units.count {
            let c = units[i]
            out.append(c)
            i += 1
            if inString {
                if c == backslash, i < units.count {
                    out.append(units[i])
                    i += 1
                } else if c == quote {
                    inString = false
                }
            } else if c == quote {
                inString = true
                guard failures < maxFailures, let nested = nested(units, from: i) else { continue }
                guard let escaped = nested.escaped else {
                    failures += 1
                    continue
                }
                out += escaped
                i = nested.end
                changed = true
            }
        }
        guard changed else { return nil }
        let result = String(decoding: out, as: UTF16.self)
        return (try? JSONParser.parse(result)) == nil ? nil : result
    }

    private static let quote: UInt16 = 0x22, backslash: UInt16 = 0x5C

    /// 从字符串内容开头起按括号配对找真正的结束引号。
    /// 返回 nil 表示这个字符串不需要处理；escaped 为 nil 表示尝试失败。
    private static func nested(_ units: [UInt16], from start: Int) -> (escaped: [UInt16]?, end: Int)? {
        var i = skipBlank(units, start)
        guard i < units.count, units[i] == 0x7B || units[i] == 0x5B else { return nil }
        var out = Array(units[start..<i])
        var depth = 0, inner = false, bare = false
        while i < units.count {
            let c = units[i]
            if c == backslash, i + 1 < units.count {
                if units[i + 1] == quote { inner.toggle() }
                out += units[i...(i + 1)]
                i += 2
                continue
            }
            if c == quote {
                inner.toggle()
                bare = true
                out.append(backslash)
            } else if !inner {
                if c == 0x7B || c == 0x5B { depth += 1 }
                if c == 0x7D || c == 0x5D { depth -= 1 }
            }
            out.append(c)
            i += 1
            guard depth == 0 else { continue }
            let end = skipBlank(units, i)
            guard end < units.count, units[end] == quote else { return (nil, start) }
            // 本来就转义正确的字符串不动
            guard bare else { return nil }
            out += units[i..<end]
            let raw = "\"" + String(decoding: out, as: UTF16.self) + "\""
            guard let content = JSONStructure.decodeString(raw),
                  (try? JSONParser.parse(content)) != nil else { return (nil, start) }
            return (out, end)
        }
        return (nil, start)
    }

    /// 跳过空格和字面量 \n \t \r。
    private static func skipBlank(_ units: [UInt16], _ from: Int) -> Int {
        var i = from
        while i < units.count {
            if units[i] == 0x20 {
                i += 1
            } else if units[i] == backslash, i + 1 < units.count, [0x6E, 0x74, 0x72].contains(units[i + 1]) {
                i += 2
            } else {
                break
            }
        }
        return i
    }
}
