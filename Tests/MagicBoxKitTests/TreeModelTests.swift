import JSONCore
import Testing
@testable import MagicBoxKit

private func tree(_ text: String) throws -> TreeModel {
    TreeModel(root: try JSONParser.parse(text))
}

@Suite struct TreeModelTests {
    @Test func rowsShowPaths() throws {
        let rows = try tree(#"{"tools":["json"],"a b":1,"中":true}"#).rows
        #expect(rows.map(\.path) == ["$", "$.tools", "$.tools[0]", #"$["a b"]"#, "$.中"])
        #expect(rows.map(\.label) == ["root", "tools", "0", "a b", "中"])
        #expect(rows.map(\.preview) == ["{3}", "[1]", #""json""#, "1", "true"])
        #expect(rows.map(\.depth) == [0, 1, 2, 1, 1])
    }
    @Test func duplicateKeysHaveDistinctIds() throws {
        let rows = try tree(#"{"b":1,"b":2}"#).rows
        #expect(Set(rows.map(\.id)).count == 3)
    }
    @Test func collapseRemovesDescendants() throws {
        var model = try tree(#"{"a":{"b":[1]},"c":2}"#)
        model.toggle(model.rows[1].id)
        #expect(model.rows.map(\.label) == ["root", "a", "c"])
        #expect(!model.isExpanded(model.rows[1].id))
        model.toggle(model.rows[1].id)
        #expect(model.rows.count == 5)
    }
    @Test func valueTextIsFormattedSubtree() throws {
        let model = try tree(#"{"a":{"b":1},"s":"x\ny"}"#)
        #expect(model.valueText(model.rows[1].id) == "{\n  \"b\": 1\n}")
        #expect(model.valueText(model.rows[3].id) == #""x\ny""#)
    }
    @Test func hugeArrayStartsCollapsed() throws {
        let model = try tree("{\"big\":[" + Array(repeating: "1", count: 201).joined(separator: ",") + "]}")
        #expect(model.rows.map(\.label) == ["root", "big"])
        #expect(model.rows[1].isExpandable)
    }
    @Test func manySmallContainersDoNotAllExpand() throws {
        let inner = "[" + Array(repeating: "1", count: 100).joined(separator: ",") + "]"
        let model = try tree("[" + Array(repeating: inner, count: 100).joined(separator: ",") + "]")
        #expect(model.rows.count <= 2200)
    }
}
