import Testing
@testable import JSONCore

@Suite struct NestedTests {
    @Test func expandsNestedStringsRecursively() throws {
        let root = try JSONParser.parse(#"{"d":"{\n\t\"a\" : \"[1.50]\"\n}","s":"{no","e":"{}"}"#)
        let expanded = try #require(JSONNested.expand(root))
        #expect(JSONFormatter.minify(expanded) == #"{"d":{"a":[1.50]},"s":"{no","e":"{}"}"#)
    }

    @Test func nilWhenNothingNested() throws {
        #expect(JSONNested.expand(try JSONParser.parse(#"{"a":"x","b":[1]}"#)) == nil)
    }
}
