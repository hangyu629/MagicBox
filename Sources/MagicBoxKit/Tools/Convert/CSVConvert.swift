import Foundation
import JSONCore

enum CSVConvert {
    static func json(from text: String, inferTypes: Bool) throws -> String {
        let rows = try parse(text)
        guard let header = rows.first else { throw ConvertError(message: "没有可转换的内容") }
        if let repeated = Dictionary(grouping: header, by: { $0 }).first(where: { $0.value.count > 1 })?.key {
            throw ConvertError(line: 1, message: "表头有重名列：\(repeated)")
        }
        let objects = try rows.dropFirst().enumerated().map { index, row in
            guard row.count <= header.count else {
                throw ConvertError(message: "第 \(index + 2) 条记录有 \(row.count) 列，表头只有 \(header.count) 列")
            }
            return "{" + header.enumerated().map { column, name in
                let value = column < row.count ? row[column] : ""
                let typed = inferTypes && (value == "true" || value == "false" || Convert.isJSONNumber(value))
                return Convert.quote(name) + ":" + (structure(value) ?? (typed ? value : Convert.quote(value)))
            }.joined(separator: ",") + "}"
        }
        return "[" + objects.joined(separator: ",") + "]"
    }

    /// 单元格里是 JSON 对象或数组时还原成结构（JSON → CSV 就是这样写进去的），嵌套字符串一并展开。
    private static func structure(_ cell: String) -> String? {
        let text = cell.trimmingCharacters(in: .whitespacesAndNewlines)
        guard text.first == "{" || text.first == "[", let node = try? JSONParser.parse(text) else { return nil }
        return JSONFormatter.minify(JSONNested.expand(node) ?? node)
    }

    /// RFC 4180。分隔符取首行里出现最多的逗号、分号或制表符。
    private static func parse(_ text: String) throws -> [[String]] {
        var scalars = Array(text.unicodeScalars)
        if scalars.first == "\u{FEFF}" { scalars.removeFirst() }
        let first = scalars.prefix { $0 != "\n" }
        let separator = ([",", ";", "\t"] as [Unicode.Scalar]).max { a, b in
            first.count { $0 == a } < first.count { $0 == b }
        }.flatMap { best in first.contains(best) ? best : nil } ?? ","

        var rows: [[String]] = [], row: [String] = [], field = String.UnicodeScalarView()
        var quoted = false, wasQuoted = false, i = 0, line = 1, openedAt = 1
        func endField() {
            row.append(String(field))
            field = .init()
            wasQuoted = false
        }
        func endRow() {
            // 空行跳过
            if !(row.isEmpty && field.isEmpty && !wasQuoted) {
                endField()
                rows.append(row)
            }
            row = []
        }
        while i < scalars.count {
            let c = scalars[i]
            if c == "\n" { line += 1 }
            if quoted {
                if c != "\"" {
                    field.append(c)
                } else if i + 1 < scalars.count, scalars[i + 1] == "\"" {
                    field.append(c)
                    i += 1
                } else {
                    quoted = false
                }
            } else if c == "\"", field.isEmpty, !wasQuoted {
                quoted = true
                wasQuoted = true
                openedAt = line
            } else if c == separator {
                endField()
            } else if c == "\n" {
                endRow()
            } else if c != "\r" || (i + 1 < scalars.count && scalars[i + 1] != "\n") {
                field.append(c)
            }
            i += 1
        }
        guard !quoted else { throw ConvertError(line: openedAt, message: "引号没有闭合") }
        endRow()
        return rows
    }

    static func csv(from root: JSONNode) throws -> String {
        let items: [JSONNode]
        switch root.kind {
        case .array(let list): items = list
        case .object: items = [root]
        default: throw ConvertError(message: "JSON 需要是对象或数组")
        }
        guard !items.isEmpty else { throw ConvertError(message: "数组是空的") }
        func decode(_ raw: String) -> String { JSONStructure.decodeString(raw) ?? String(raw.dropFirst().dropLast()) }
        func cell(_ node: JSONNode?) -> String {
            let value = switch node?.kind {
            case .string(let raw): decode(raw)
            case .number(let raw): raw
            case .bool(let flag): flag ? "true" : "false"
            case .null, nil: ""
            case .object, .array: node.map(JSONFormatter.minify) ?? ""
            }
            return escape(value)
        }
        let objects = items.count { if case .object = $0.kind { true } else { false } }
        if objects == 0 { return (["value"] + items.map { cell($0) }).joined(separator: "\n") }
        guard objects == items.count else { throw ConvertError(message: "数组里对象和其他值混在一起，无法对应成列") }

        var columns: [String] = [], seen: Set<String> = []
        let records = items.map { item -> [String: JSONNode] in
            guard case .object(let members) = item.kind else { return [:] }
            var record: [String: JSONNode] = [:]
            for member in members {
                let name = decode(member.key)
                if seen.insert(name).inserted { columns.append(name) }
                record[name] = member.value
            }
            return record
        }
        let lines = records.map { record in columns.map { cell(record[$0]) }.joined(separator: ",") }
        return ([columns.map(escape).joined(separator: ",")] + lines).joined(separator: "\n")
    }

    private static func escape(_ value: String) -> String {
        let needsQuotes = value.contains { ",\"\n\r\r\n".contains($0) } || value.first == " " || value.last == " "
        return needsQuotes ? "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\"" : value
    }
}
