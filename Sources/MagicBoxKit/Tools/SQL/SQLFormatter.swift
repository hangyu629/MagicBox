import Foundation

/// 只改空白和关键字大小写。输出的记号序列与输入不一致时宁可放弃。
enum SQLFormatter {
    static func format(_ sql: String, indent: Int, uppercase: Bool) throws(SQLError) -> String {
        try render(sql, indent: indent, uppercase: uppercase, layout: true)
    }

    static func minify(_ sql: String, uppercase: Bool) throws(SQLError) -> String {
        try render(sql, indent: 0, uppercase: uppercase, layout: false)
    }

    /// 只切换关键字大小写，排版不动。哪些词算关键字与格式化时一致。
    static func recase(_ sql: String, uppercase: Bool) throws(SQLError) -> String {
        let source = try checked(sql)
        let target = try SQLTokenizer.tokens(in: minify(sql, uppercase: uppercase))
        var units = Array(sql.utf16)
        for (old, new) in zip(source, target) where old.kind == .word && old.text != new.text {
            let replacement = Array(new.text.utf16)
            if replacement.count == old.range.count { units.replaceSubrange(old.range, with: replacement) }
        }
        return String(decoding: units, as: UTF16.self)
    }

    /// 词法与括号检查通过后的语句数。
    static func statementCount(_ sql: String) throws(SQLError) -> Int {
        let tokens = try checked(sql)
        var count = 0, open = false
        for token in tokens where token.kind != .comment {
            if token.text == ";" { open = false }
            else if !open { open = true; count += 1 }
        }
        return count
    }

    private static func checked(_ sql: String) throws(SQLError) -> [SQLToken] {
        let tokens = try SQLTokenizer.tokens(in: sql)
        var opened: [Int] = []
        for token in tokens where token.kind == .punct {
            if token.text == "(" { opened.append(token.range.lowerBound) }
            if token.text == ")", opened.popLast() == nil {
                throw SQLError(offset: token.range.lowerBound, message: "多余的右括号")
            }
        }
        if let offset = opened.last { throw SQLError(offset: offset, message: "括号没有闭合") }
        return tokens
    }

    private static func render(_ sql: String, indent: Int, uppercase: Bool, layout: Bool) throws(SQLError) -> String {
        let tokens = try checked(sql)
        var writer = Writer(tokens: tokens, step: indent, uppercase: uppercase, layout: layout)
        writer.run()
        let result = try SQLTokenizer.tokens(in: writer.out)
        guard result.count == tokens.count, zip(result, tokens).allSatisfy({ $0.upper == $1.upper }) else {
            throw SQLError(offset: 0, message: "这段语句无法安全格式化，已保持原样")
        }
        return writer.out
    }

    static let reserved: Set<String> = Set("""
    ADD ALL ALTER ANALYZE AND AS ASC BEFORE BETWEEN BIGINT BINARY BLOB BOTH BY CALL CASCADE CASE CHANGE CHAR \
    CHARACTER CHECK COLLATE COLUMN CONDITION CONSTRAINT CONTINUE CONVERT CREATE CROSS CURRENT_DATE CURRENT_TIME \
    CURRENT_TIMESTAMP CURRENT_USER CURSOR DATABASE DATABASES DECIMAL DECLARE DEFAULT DELAYED DELETE DESC DESCRIBE \
    DISTINCT DISTINCTROW DIV DOUBLE DROP DUAL EACH ELSE ELSEIF ENCLOSED ESCAPED EXCEPT EXISTS EXIT EXPLAIN FALSE \
    FETCH FLOAT FOR FORCE FOREIGN FROM FULLTEXT GRANT GROUP HAVING IF IGNORE IN INDEX INFILE INNER INOUT INSERT \
    INT INTEGER INTERSECT INTERVAL INTO IS ITERATE JOIN KEY KEYS KILL LEADING LEAVE LEFT LIKE LIMIT LINES LOAD \
    LOCK LONGBLOB LONGTEXT LOOP MATCH MEDIUMINT MOD NATURAL NOT NULL NUMERIC ON OPTIMIZE OPTION OPTIONALLY OR \
    ORDER OUT OUTER OUTFILE OVER PARTITION PRIMARY PROCEDURE RANGE READ RECURSIVE REFERENCES REGEXP RELEASE \
    RENAME REPEAT REPLACE REQUIRE RESTRICT RETURN REVOKE RIGHT RLIKE SCHEMA SELECT SET SHOW SMALLINT SPATIAL SQL \
    STRAIGHT_JOIN TABLE TERMINATED THEN TINYINT TO TRAILING TRIGGER TRUE UNDO UNION UNIQUE UNLOCK UNSIGNED UPDATE \
    USAGE USE USING VALUES VARBINARY VARCHAR VARYING WHEN WHERE WHILE WINDOW WITH WRITE XOR ZEROFILL
    """.split(whereSeparator: \.isWhitespace).map(String.init))
}

private struct Writer {
    /// block：语句或子查询；list：建表列清单；paren：行内括号。
    enum Kind { case block, list, paren, when }
    struct Frame {
        let kind: Kind
        let indent: Int
        var clause = ""
    }

    let tokens: [SQLToken]
    let step: Int
    let uppercase, layout: Bool
    var out = ""
    private var frames = [Frame(kind: .block, indent: 0)]
    private var pending: Int?
    private var blankLine = false
    private var lineIndent = 0
    private var previous: SQLToken?
    private var previousIsUnary = false
    private var statement = ""
    private var between = false

    init(tokens: [SQLToken], step: Int, uppercase: Bool, layout: Bool) {
        self.tokens = tokens
        self.step = step
        self.uppercase = uppercase
        self.layout = layout
    }

    private func word(_ k: Int) -> String {
        k >= 0 && k < tokens.count && tokens[k].kind == .word ? tokens[k].upper : ""
    }

    private mutating func newline(_ level: Int) {
        if layout { pending = max(0, level) }
    }

    mutating func run() {
        var i = 0
        while i < tokens.count {
            let token = tokens[i]
            if statement.isEmpty, token.kind != .comment { statement = token.upper }
            if token.kind == .comment {
                comment(token)
                i += 1
                continue
            }
            let frame = frames[frames.count - 1]
            let qualified = previous?.text == "."
            let w = qualified ? "" : word(i)

            if frame.kind == .block, let length = clause(at: i, w) {
                let base = frame.indent
                let isJoin = word(i + length - 1) == "JOIN" || w == "STRAIGHT_JOIN"
                newline(base)
                for k in i..<i + length { emit(tokens[k], keyword: true) }
                i += length
                if isJoin { continue }
                var name = w
                if w == "ON" { name = "SET" }
                frames[frames.count - 1].clause = name
                if name == "SELECT" {
                    while ["DISTINCT", "ALL", "DISTINCTROW", "SQL_NO_CACHE", "SQL_CALC_FOUND_ROWS"].contains(word(i)) {
                        emit(tokens[i])
                        i += 1
                    }
                }
                if ["SELECT", "SET", "VALUES"].contains(name) { newline(base + 1) }
                if name == "UNION" { newline(base) }
                continue
            }

            switch token.text {
            case "(" where token.kind == .punct:
                emit(token)
                let next = word(i + 1)
                if next == "SELECT" || next == "WITH" {
                    frames.append(Frame(kind: .block, indent: lineIndent + 1))
                    newline(lineIndent + 1)
                } else if statement == "CREATE", frames.count == 1 {
                    frames.append(Frame(kind: .list, indent: lineIndent + 1))
                    newline(lineIndent + 1)
                } else {
                    frames.append(Frame(kind: .paren, indent: lineIndent))
                }
            case ")" where token.kind == .punct:
                while frames.last?.kind == .when { frames.removeLast() }
                if let closed = frames.popLast(), closed.kind == .block || closed.kind == .list {
                    newline(closed.indent - 1)
                }
                if frames.isEmpty { frames = [Frame(kind: .block, indent: 0)] }
                emit(token)
            case "," where token.kind == .punct:
                emit(token)
                if frame.kind == .list { newline(frame.indent) }
                else if frame.kind == .block {
                    if ["SELECT", "SET", "VALUES"].contains(frame.clause) { newline(frame.indent + 1) }
                    else if frame.clause == "WITH" { newline(frame.indent) }
                }
            case ";" where token.kind == .punct:
                pending = nil
                emit(token)
                frames = [Frame(kind: .block, indent: 0)]
                statement = ""
                between = false
                if layout {
                    pending = 0
                    blankLine = true
                }
            default:
                if w == "CASE" {
                    emit(token)
                    frames.append(Frame(kind: .when, indent: lineIndent))
                } else if frame.kind == .when, w == "WHEN" || w == "ELSE" {
                    newline(frame.indent + 1)
                    emit(token)
                } else if frame.kind == .when, w == "END" {
                    newline(frame.indent)
                    emit(token, keyword: true)
                    frames.removeLast()
                } else {
                    if w == "BETWEEN" { between = true }
                    if w == "AND", between {
                        between = false
                    } else if ["AND", "OR", "XOR"].contains(w), frame.kind == .block,
                              frame.clause == "WHERE" || frame.clause == "HAVING" {
                        newline(frame.indent + 1)
                    }
                    emit(token, keyword: w == "OFFSET" && frame.clause == "LIMIT")
                }
            }
            i += 1
        }
    }

    /// 从 i 开始的子句关键字占几个记号。
    private func clause(at i: Int, _ w: String) -> Int? {
        let before = previous?.upper ?? ""
        let next = word(i + 1)
        switch w {
        case "SELECT", "WHERE", "HAVING", "LIMIT", "WINDOW": return 1
        case "FROM": return 1
        case "UNION": return next == "ALL" || next == "DISTINCT" ? 2 : 1
        case "GROUP", "ORDER": return next == "BY" ? 2 : nil
        case "INSERT", "REPLACE":
            if tokens.indices.contains(i + 1), tokens[i + 1].text == "(" { return nil }
            return next == "INTO" ? 2 : 1
        case "DELETE": return before == "ON" ? nil : next == "FROM" ? 2 : 1
        case "UPDATE": return ["FOR", "ON", "KEY"].contains(before) ? nil : 1
        case "SET": return before != "CHARACTER" && ["UPDATE", "INSERT", "REPLACE"].contains(statement) ? 1 : nil
        case "VALUES":
            return ["INSERT", "REPLACE"].contains(statement) && frames.last?.clause != "SET" ? 1 : nil
        case "WITH": return previous == nil || before == ";" || before == "(" ? 1 : nil
        case "ON": return next == "DUPLICATE" && word(i + 2) == "KEY" && word(i + 3) == "UPDATE" ? 4 : nil
        case "STRAIGHT_JOIN", "JOIN": return 1
        case "LEFT", "RIGHT", "INNER", "CROSS", "NATURAL":
            for length in 2...4 where word(i + length - 1) == "JOIN" {
                if (i + 1..<i + length - 1).allSatisfy({ ["LEFT", "RIGHT", "INNER", "OUTER"].contains(word($0)) }) {
                    return length
                }
            }
            return nil
        default: return nil
        }
    }

    private mutating func comment(_ token: SQLToken) {
        if token.isLineComment {
            let resume = pending
            if previous != nil, !token.newlineBefore {
                out += " " + token.text
            } else {
                if layout { pending = pending ?? lineIndent }
                emit(token)
            }
            // 行注释之后必须换行，否则会吞掉后面的语句
            pending = resume ?? pending ?? lineIndent
            previous = token
        } else {
            emit(token)
        }
    }

    private mutating func emit(_ token: SQLToken, keyword: Bool = false) {
        var text = token.text
        if token.kind == .word, previous?.text != ".",
           keyword || SQLFormatter.reserved.contains(token.upper), !nextIsDot(token) {
            text = uppercase ? token.upper : token.text.lowercased()
        }
        if out.isEmpty {
            pending = nil
        } else if let level = pending {
            out += blankLine ? "\n\n" : "\n"
            out += String(repeating: " ", count: level * step)
            lineIndent = level
            pending = nil
            blankLine = false
        } else if previous?.isLineComment == true {
            out += "\n"
        } else if needsSpace(before: token) {
            out += " "
        }
        previousIsUnary = isUnary(token)
        out += text
        previous = token
    }

    private func nextIsDot(_ token: SQLToken) -> Bool {
        var low = 0, high = tokens.count
        while low < high {
            let mid = (low + high) / 2
            if tokens[mid].range.lowerBound <= token.range.lowerBound { low = mid + 1 } else { high = mid }
        }
        return low < tokens.count && tokens[low].text == "."
    }

    private func isUnary(_ token: SQLToken) -> Bool {
        guard token.kind == .op, ["-", "+", "~", "!"].contains(token.text) else { return false }
        guard let previous else { return true }
        return previous.kind == .op || previous.text == "(" || previous.text == ","
            || (previous.kind == .word && previous.upper != "END" && SQLFormatter.reserved.contains(previous.upper))
    }

    private func needsSpace(before token: SQLToken) -> Bool {
        guard let previous else { return false }
        if token.kind == .punct, [",", ";", ")", "."].contains(token.text) { return false }
        if previous.kind == .punct, previous.text == "(" || previous.text == "." { return false }
        // 账号写法 'u'@'%' 和字符集前缀 _utf8'x' 的粘连保持原样
        if token.text == "@" || previous.text == "@" { return token.spaceBefore }
        if previous.kind == .word, token.kind == .string { return token.spaceBefore }
        if token.text == "(", previous.kind == .word || previous.kind == .quoted {
            // 函数名与括号是否相连会影响 MySQL 的解析，非关键字保持原样
            let spaced: Set<String> = ["IN", "AS", "ON", "AND", "OR", "NOT", "EXISTS", "FROM", "JOIN", "WHERE", "SELECT",
                                       "UNION", "ALL", "ANY", "SOME", "THEN", "WHEN", "ELSE", "OVER", "USING", "KEY"]
            return spaced.contains(previous.upper) || token.spaceBefore
        }
        if previousIsUnary { return previous.text == "-" && token.text.hasPrefix("-") }
        return true
    }
}
