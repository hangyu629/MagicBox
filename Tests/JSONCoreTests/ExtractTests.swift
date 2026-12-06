import Testing
@testable import JSONCore

@Suite struct ExtractTests {
    private let text = """
    {"id":1,"watch":[{"slotId":"a","msgs":["X","Y","X"]},{"slotId":"b","msgs":["X"],"inner":{"msgs":"Z"}}],
     "other":{"m\\u0073gs":[],"Msgs":7,"nested":{"watch":{"msgs":null}}}}
    """

    private func run(_ query: String, caseSensitive: Bool = false) throws -> [FieldMatch] {
        FieldExtractor.matches(in: try JSONParser.parse(text), query: query, caseSensitive: caseSensitive)
    }

    @Test func findsKeysAtAnyDepthInDocumentOrder() throws {
        let found = try run("msgs")
        #expect(found.map(\.path) == [
            "$.watch[0].msgs", "$.watch[1].msgs", "$.watch[1].inner.msgs",
            "$.other.msgs", "$.other.Msgs", "$.other.nested.watch.msgs",
        ])
        let utf16 = Array(text.utf16)
        for match in found {
            // 偏移指向键的开头，范围到值的结尾
            #expect(utf16[match.keyStart] == 0x22)
            #expect(match.keyStart < match.end && match.end <= utf16.count)
        }
        #expect(String(decoding: utf16[found[1].keyStart..<found[1].end], as: UTF16.self) == #""msgs":["X"]"#)
    }

    @Test func caseAndPathSuffix() throws {
        #expect(try run("msgs", caseSensitive: true).map(\.path).contains("$.other.Msgs") == false)
        #expect(try run("watch.msgs").map(\.path) == ["$.watch[0].msgs", "$.watch[1].msgs", "$.other.nested.watch.msgs"])
        #expect(try run("inner.msgs").map(\.path) == ["$.watch[1].inner.msgs"])
        #expect(try run("nope").isEmpty && run("").isEmpty && run("  ").isEmpty)
    }

    @Test func groupsAndCountsValues() throws {
        let summary = FieldExtractor.summary(of: try run("msgs"), flatten: true)
        #expect(summary.matchCount == 6)
        #expect(summary.entries.map { "\($0.text)×\($0.count)" } == ["X×3", "Y×1", "Z×1", "7×1", "null×1"])
        #expect(summary.entries[0].locations.count == 3)
        #expect(summary.entries[0].paths.first == "$.watch[0].msgs")
        let whole = FieldExtractor.summary(of: try run("msgs"), flatten: false)
        #expect(whole.entries.first { $0.text == #"["X","Y","X"]"# }?.count == 1)
    }

    @Test func kindsAreNotMerged() throws {
        let node = try JSONParser.parse(#"{"a":[1,"1",true,"true",null,"null"]}"#)
        let summary = FieldExtractor.summary(of: FieldExtractor.matches(in: node, query: "a", caseSensitive: false), flatten: true)
        #expect(summary.entries.count == 6)
    }

    @Test func handlesDeepAndWideDocuments() throws {
        let deep = String(repeating: #"{"k":"#, count: 400) + "1" + String(repeating: "}", count: 400)
        #expect(FieldExtractor.matches(in: try JSONParser.parse(deep), query: "k", caseSensitive: false).count == 400)
        let wide = "[" + (0..<20_000).map { #"{"id":\#($0),"tag":"t\#($0 % 5)"}"# }.joined(separator: ",") + "]"
        let summary = FieldExtractor.summary(of: FieldExtractor.matches(in: try JSONParser.parse(wide), query: "tag", caseSensitive: false), flatten: true)
        #expect(summary.matchCount == 20_000 && summary.entries.count == 5 && summary.entries[0].count == 4_000)
    }
}
