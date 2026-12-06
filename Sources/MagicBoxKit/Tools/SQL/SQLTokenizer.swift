import Foundation

struct SQLToken: Equatable, Sendable {
    enum Kind: Sendable { case word, quoted, string, number, comment, op, punct }
    let kind: Kind
    let text: String
    /// UTF-16 范围。
    let range: Range<Int>
    let spaceBefore, newlineBefore: Bool

    var isLineComment: Bool { kind == .comment && !text.hasPrefix("/*") }
    var upper: String { kind == .word ? text.uppercased() : text }
}

struct SQLError: Error, Equatable {
    let offset: Int
    let message: String
}

/// MySQL 词法切分。
enum SQLTokenizer {
    private static let operators = ["->>", "<=>", "<<", ">>", "<>", "<=", ">=", "!=", ":=", "||", "&&", "->"]
        .map { Array($0.utf16) }

    static func tokens(in sql: String) throws(SQLError) -> [SQLToken] {
        let units = Array(sql.utf16)
        var out: [SQLToken] = []
        var i = 0, space = false, newline = false

        func at(_ k: Int) -> UInt16 { k < units.count ? units[k] : 0 }
        func char(_ c: Character) -> UInt16 { c.utf16.first! }
        func isDigit(_ c: UInt16) -> Bool { c >= 48 && c <= 57 }
        func isWord(_ c: UInt16) -> Bool {
            isDigit(c) || (65...90).contains(c) || (97...122).contains(c) || c == 95 || c == 36
                || (c >= 0x80 && c != 0x3000 && c != 0xA0)
        }
        func isBlank(_ c: UInt16) -> Bool { c == 32 || c == 9 || c == 10 || c == 13 || c == 0 }
        func add(_ kind: SQLToken.Kind, _ end: Int) {
            out.append(SQLToken(kind: kind, text: String(decoding: units[i..<end], as: UTF16.self),
                                range: i..<end, spaceBefore: space, newlineBefore: newline))
            i = end
            space = false
            newline = false
        }

        while i < units.count {
            let c = units[i]
            if c == 32 || c == 9 || c == 10 || c == 13 || c == 0x3000 || c == 0xA0 || c == 0xFEFF {
                space = true
                if c == 10 { newline = true }
                i += 1
            } else if c == char("#") || (c == char("-") && at(i + 1) == char("-") && isBlank(at(i + 2))) {
                var end = i
                while end < units.count, units[end] != 10, units[end] != 13 { end += 1 }
                add(.comment, end)
            } else if c == char("/") && at(i + 1) == char("*") {
                var end = i + 2
                while end < units.count, !(units[end] == char("*") && at(end + 1) == char("/")) { end += 1 }
                guard end < units.count else { throw SQLError(offset: i, message: "注释没有结束") }
                add(.comment, end + 2)
            } else if c == char("'") || c == char("\"") || c == char("`") {
                var end = i + 1
                var closed = false
                while end < units.count {
                    if units[end] == char("\\"), c != char("`") {
                        end += 2
                    } else if units[end] == c {
                        if at(end + 1) == c { end += 2; continue }
                        end += 1
                        closed = true
                        break
                    } else {
                        end += 1
                    }
                }
                guard closed else {
                    throw SQLError(offset: i, message: c == char("`") ? "反引号没有闭合" : "引号没有闭合")
                }
                add(c == char("`") ? .quoted : .string, end)
            } else if isDigit(c) || (c == char(".") && isDigit(at(i + 1)) && out.last?.kind != .word && out.last?.kind != .quoted) {
                var end = i + 1
                while end < units.count {
                    let n = units[end]
                    if isWord(n) || n == char(".") { end += 1 }
                    else if (n == char("+") || n == char("-")), units[end - 1] | 0x20 == char("e"), isDigit(c) { end += 1 }
                    else { break }
                }
                add(.number, end)
            } else if isWord(c) || (c == char("@") && (isWord(at(i + 1)) || at(i + 1) == char("@"))) {
                var end = i + 1
                while end < units.count, isWord(units[end]) || (c == char("@") && units[end] == char("@") && end == i + 1) { end += 1 }
                add(.word, end)
            } else if c == char("(") || c == char(")") || c == char(",") || c == char(";") || c == char(".") {
                add(.punct, i + 1)
            } else if let op = operators.first(where: { i + $0.count <= units.count && units[i..<i + $0.count].elementsEqual($0) }) {
                add(.op, i + op.count)
            } else {
                add(.op, i + 1)
            }
        }
        return out
    }
}
