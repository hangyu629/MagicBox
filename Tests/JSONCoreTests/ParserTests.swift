import Testing
import JSONCore

private func members(_ node: JSONNode) -> [JSONMember] {
    guard case .object(let m) = node.kind else { return [] }
    return m
}

private func failure(_ text: String) -> JSONParseError? {
    do { _ = try JSONParser.parse(text); return nil } catch { return error }
}

private func nested(_ n: Int) -> String {
    String(repeating: "[", count: n) + String(repeating: "]", count: n)
}

@Suite struct ParserTests {
    @Test func preservesOrderAndDuplicates() throws {
        let node = try JSONParser.parse(#"{"b":1,"a":2,"b":3}"#)
        #expect(members(node).map(\.key) == [#""b""#, #""a""#, #""b""#])
    }

    @Test(arguments: ["12345678901234567890", "1.50e+3", #""中\/""#, "-0.0E-1"])
    func keepsRawLexemes(raw: String) throws {
        let node = try JSONParser.parse(raw)
        switch node.kind {
        case .number(let s), .string(let s): #expect(s == raw)
        default: Issue.record("unexpected kind")
        }
    }

    @Test func acceptsTopLevelScalar() throws {
        #expect(try JSONParser.parse("true").kind == .bool(true))
        #expect(try JSONParser.parse(" null ").kind == .null)
        #expect(try JSONParser.parse(" null ").range == 1..<5)
        #expect(try JSONParser.parse("3").kind == .number("3"))
        #expect(try JSONParser.parse(#""x""#).kind == .string(#""x""#))
    }

    @Test(arguments: [
        ("[1,]", JSONParseError.Reason.trailingComma),
        (#"{"a":1,}"#, .trailingComma),
        ("//a", .comment),
        ("[1 /* x */]", .comment),
        (#"{"a":"#, .unexpectedEnd),
        ("[1", .unexpectedEnd),
        ("01", .invalidNumber),
        ("1.", .invalidNumber),
        ("-", .invalidNumber),
        (#""\q""#, .invalidEscape),
        (#""\u12G4""#, .invalidEscape),
        (#""abc"#, .unterminatedString),
        ("\"a\tb\"", .controlCharacterInString),
        ("{} {}", .extraContent),
        ("{a:1}", .unexpectedCharacter),
        ("nul", .unexpectedCharacter),
        ("", .empty),
        (" \n ", .empty),
    ])
    func rejects(input: String, reason: JSONParseError.Reason) {
        #expect(failure(input)?.reason == reason)
        #expect(failure(input)?.message.isEmpty == false)
    }

    @Test func errorPositionCRLF() {
        let e = failure("{\r\n  \"a\": x\r\n}")
        #expect(e?.line == 2)
        #expect(e?.column == 8)
    }

    @Test func errorPositionEmoji() {
        #expect(failure(#"["😀", x]"#)?.offset == 7)
    }

    @Test func ignoresLeadingBOM() throws {
        #expect(try JSONParser.parse("\u{FEFF}{}").range == 1..<3)
    }

    @Test func depthLimit() async {
        let results = await Task.detached {
            [failure(nested(512)), failure(nested(513)), failure(nested(100_000))].map { $0?.reason }
        }.value
        #expect(results == [nil, .tooDeep, .tooDeep])
    }
}
