import AppKit
import Testing
@testable import MagicBoxKit

@MainActor @Suite struct LevelAndPathTests {
    private let text = "{\n  \"a\": {\n    \"b\": [\n      1\n    ]\n  },\n  \"c\": [\n    2\n  ]\n}"

    private func make() async -> (JSONTool, JSONModel) {
        let model = tempModel()
        model.text = text
        let tool = JSONTool(model: model)
        await tool.editor.refreshTask?.value
        return (tool, model)
    }

    @Test func foldsToLevel() async {
        let (tool, _) = await make()
        let folding = tool.editor.folding!
        tool.editor.fold(toLevel: 1)
        #expect(folding.folded == [2, 3, 7])
        #expect([1, 2, 3, 6, 7, 9, 10].map { folding.isHidden(line: $0) } == [false, false, true, true, false, true, false])
        tool.editor.fold(toLevel: 2)
        #expect(folding.folded == [3])
        tool.editor.fold(toLevel: nil)
        #expect(folding.folded.isEmpty)
        #expect(tool.actions.first { $0.id == "fold" }?.menu.map(\.id) == ["level1", "level2", "level3", "levelAll"])
    }

    @Test func statusShowsPathAtCursor() async {
        let (tool, _) = await make()
        #expect(tool.status?.detail == nil)
        let at = (text as NSString).range(of: "1").location
        tool.editor.textView.setSelectedRange(NSRange(location: at, length: 0))
        #expect(tool.status?.detail?.title == "$.a.b[0]")
    }
}
