import Testing
import JSONCore

@Suite struct StructureTests {
    @Test func foldRegions() throws {
        let text = "{\n  \"a\": [\n    1,\n    {}\n  ],\n  \"b\": []\n}"
        let regions = JSONStructure.foldRegions(of: try JSONParser.parse(text), in: text)
        #expect(regions == [
            FoldRegion(openLine: 1, closeLine: 7, isObject: true, count: 2),
            FoldRegion(openLine: 2, closeLine: 5, isObject: false, count: 2),
        ])
    }
    @Test func paths() {
        #expect(JSONStructure.path([]) == "$")
        #expect(JSONStructure.path([.key("tools"), .index(0)]) == "$.tools[0]")
        #expect(JSONStructure.path([.key("a b")]) == #"$["a b"]"#)
        #expect(JSONStructure.path([.key("1x"), .key("q\"")]) == #"$["1x"]["q\""]"#)
    }
}
