import Foundation
import JSONCore
import Yams

/// 用 Yams 读写 YAML；类型判断按 YAML 1.2 自己做，免得 yes/no、日期之类被悄悄改类型。
enum YAMLConvert {
    private static let nodeLimit = 500_000
    private static let depthLimit = 400

    static func json(from yaml: String) throws -> String {
        var documents: [String] = []
        var budget = nodeLimit
        do {
            var sequence = try Yams.compose_all(yaml: yaml)
            while let node = sequence.next() {
                documents.append(try write(node, budget: &budget, depth: 0))
            }
            if let error = sequence.error { throw error }
        } catch let error as YamlError {
            throw translate(error)
        }
        guard !documents.isEmpty else { throw ConvertError(message: "没有可转换的内容") }
        return documents.count == 1 ? documents[0] : "[" + documents.joined(separator: ",") + "]"
    }

    private static func translate(_ error: YamlError) -> ConvertError {
        switch error {
        case let .scanner(_, problem, mark, _), let .parser(_, problem, mark, _):
            ConvertError(line: mark.line, message: "YAML 语法错误：\(problem)")
        case let .composer(_, problem, mark, _):
            ConvertError(line: mark.line, message: "YAML 结构错误：\(problem)")
        case .duplicatedKeysInMapping(let keys, _):
            ConvertError(message: "YAML 里有重复的键：\(keys.joined(separator: "、"))")
        default:
            ConvertError(message: "无法解析 YAML")
        }
    }

    private static func write(_ node: Node, budget: inout Int, depth: Int) throws -> String {
        budget -= 1
        // 别名展开可能呈指数增长
        guard budget >= 0 else { throw ConvertError(message: "展开后内容过大，可能是别名嵌套造成的") }
        guard depth < depthLimit else { throw ConvertError(message: "嵌套层数过深") }
        switch node {
        case .scalar(let scalar):
            return try write(scalar)
        case .sequence(let sequence):
            return "[" + (try sequence.map { try write($0, budget: &budget, depth: depth + 1) }).joined(separator: ",") + "]"
        case .mapping(let mapping):
            var order: [String] = [], values: [String: String] = [:], explicit: Set<String> = []
            func set(_ key: String, _ value: String) {
                if values[key] == nil { order.append(key) }
                values[key] = value
            }
            for (keyNode, valueNode) in mapping {
                guard let key = keyNode.scalar else { throw ConvertError(line: keyNode.mark?.line, message: "JSON 的键只能是文字") }
                if key.string == "<<", key.style == .plain {
                    // 合并键：显式写出的键优先
                    let sources = valueNode.sequence.map { Array($0) } ?? [valueNode]
                    for source in sources {
                        guard let merged = source.mapping else { throw ConvertError(line: key.mark?.line, message: "<< 只能合并映射") }
                        for (k, v) in merged {
                            guard let name = k.string, !explicit.contains(name), values[name] == nil else { continue }
                            set(name, try write(v, budget: &budget, depth: depth + 1))
                        }
                    }
                    continue
                }
                explicit.insert(key.string)
                set(key.string, try write(valueNode, budget: &budget, depth: depth + 1))
            }
            return "{" + order.map { Convert.quote($0) + ":" + (values[$0] ?? "null") }.joined(separator: ",") + "}"
        case .alias:
            throw ConvertError(line: node.mark?.line, message: "别名指向不存在的锚点")
        }
    }

    private static func write(_ scalar: Node.Scalar) throws -> String {
        let tag = scalar.tag.description
        if tag.hasPrefix("!"), tag != "!" { throw ConvertError(line: scalar.mark?.line, message: "不支持自定义标签 \(tag)") }
        // 引号、块标量和 !!str 一律是字符串
        guard scalar.style == .plain, !tag.hasSuffix(":str") else { return Convert.quote(scalar.string) }
        return typed(scalar.string) ?? Convert.quote(scalar.string)
    }

    /// 无引号标量的非字符串类型；是字符串返回 nil。
    private static func typed(_ text: String) -> String? {
        switch text {
        case "", "~", "null", "Null", "NULL": return "null"
        case "true", "True", "TRUE": return "true"
        case "false", "False", "FALSE": return "false"
        default: break
        }
        if Convert.isJSONNumber(text) { return text }
        if text.range(of: #"^0x[0-9a-fA-F]+$"#, options: .regularExpression) != nil {
            return UInt64(text.dropFirst(2), radix: 16).map(String.init)
        }
        if text.range(of: #"^0o[0-7]+$"#, options: .regularExpression) != nil {
            return UInt64(text.dropFirst(2), radix: 8).map(String.init)
        }
        // +5、.5、5. 这类写法 JSON 不认，规整后再判断
        var number = text.hasPrefix("+") ? String(text.dropFirst()) : text
        if number.hasPrefix(".") { number = "0" + number }
        if number.hasPrefix("-.") { number = "-0" + number.dropFirst() }
        if number.hasSuffix(".") { number += "0" }
        return number != text && Convert.isJSONNumber(number) ? number : nil
    }

    static func yaml(from root: JSONNode) throws -> String {
        func string(_ value: String) -> Node {
            // 可能被任何版本的 YAML 读成别的类型时加引号
            let ambiguous = typed(value) != nil || value == "<<" || value == "="
                || ["y", "n", "yes", "no", "on", "off"].contains(value.lowercased())
                || value.range(of: #"^[-+]?\.?\d"#, options: .regularExpression) != nil
                || value.contains("\n")
            return Node(value, .implicit, ambiguous ? .doubleQuoted : .any)
        }
        func decode(_ raw: String) -> String { JSONStructure.decodeString(raw) ?? String(raw.dropFirst().dropLast()) }
        func build(_ node: JSONNode) -> Node {
            switch node.kind {
            case .object(let members): Node(members.map { (string(decode($0.key)), build($0.value)) })
            case .array(let items): Node(items.map(build))
            case .string(let raw): string(decode(raw))
            case .number(let raw): Node(raw, .implicit, .plain)
            case .bool(let value): Node(value ? "true" : "false", .implicit, .plain)
            case .null: Node("null", .implicit, .plain)
            }
        }
        let out = try Yams.serialize(node: build(root), indent: 2, width: -1, allowUnicode: true)
        return String(out.reversed().drop(while: \.isNewline).reversed())
    }
}
