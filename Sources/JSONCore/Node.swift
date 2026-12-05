/// 解析结果。所有范围和偏移都以 UTF-16 为单位。
public struct JSONNode: Sendable, Equatable {
    public indirect enum Kind: Sendable, Equatable {
        case object([JSONMember]), array([JSONNode]), string(String), number(String), bool(Bool), null
    }

    public let kind: Kind
    public let range: Range<Int>

    public init(kind: Kind, range: Range<Int>) {
        self.kind = kind
        self.range = range
    }
}

public struct JSONMember: Sendable, Equatable {
    public let key: String
    public let keyRange: Range<Int>
    public let value: JSONNode
}

public struct JSONParseError: Error, Sendable, Equatable {
    public enum Reason: Sendable, Equatable {
        case unexpectedEnd, unexpectedCharacter, trailingComma, comment, unterminatedString
        case invalidEscape, invalidNumber, controlCharacterInString, extraContent, tooDeep, empty
    }

    public let offset: Int
    public let line: Int
    public let column: Int
    public let reason: Reason

    public var message: String {
        switch reason {
        case .unexpectedEnd: "内容不完整，意外结束"
        case .unexpectedCharacter: "出现了不该有的字符"
        case .trailingComma: "多余的尾随逗号"
        case .comment: "JSON 不支持注释"
        case .unterminatedString: "字符串缺少结束引号"
        case .invalidEscape: "无效的转义序列"
        case .invalidNumber: "数字格式不正确"
        case .controlCharacterInString: "字符串里有未转义的控制字符"
        case .extraContent: "JSON 结束后还有多余内容"
        case .tooDeep: "嵌套层数超过 \(JSONParser.maxDepth) 层"
        case .empty: "内容为空"
        }
    }
}
