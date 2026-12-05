import Testing
@testable import JSONCore

@Suite struct CursorPathTests {
    private let text = #"{"a b":[10,{"c":true}],"中":{"d":null}}"#

    private func path(after marker: String) throws -> String {
        let root = try JSONParser.parse(text)
        let range = try #require(text.range(of: marker))
        return JSONStructure.path(at: text.utf16.distance(from: text.startIndex, to: range.upperBound), in: root)
    }

    @Test func followsCursor() throws {
        #expect(JSONStructure.path(at: 0, in: try JSONParser.parse(text)) == "$")
        #expect(try path(after: "[1") == #"$["a b"][0]"#)
        #expect(try path(after: #"{"c":tr"#) == #"$["a b"][1].c"#)
        #expect(try path(after: #""d"#) == "$.中.d")
    }

    @Test func unescapesWholeDocument() throws {
        #expect(JSONRepair.suggestion(#"{\"a\":\"x\\ny\",\"b\":[1]}"#) == #"{"a":"x\ny","b":[1]}"#)
        #expect(JSONRepair.suggestion(#" [{\n\t\"a\":1}] "#) == "[{\n\t\"a\":1}]")
        #expect(JSONRepair.suggestion(#"{\"a\":oops}"#) == nil)
        #expect(JSONRepair.suggestion(#"{"a":1}"#) == nil)
    }
}
