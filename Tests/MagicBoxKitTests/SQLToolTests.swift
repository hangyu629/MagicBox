import AppKit
import Testing
@testable import MagicBoxKit

@MainActor func tempSQLModel(_ directory: URL? = nil) -> SQLModel {
    SQLModel(directory: directory ?? FileManager.default.temporaryDirectory.appending(path: UUID().uuidString),
             defaults: UserDefaults(suiteName: "test.\(UUID().uuidString)")!)
}

@MainActor @Suite struct SQLToolTests {
    @Test func pasteFormatsAndUndoRestores() async {
        let model = tempSQLModel()
        let tool = SQLTool(model: model)
        tool.editor.pane.undoManager.groupsByEvent = false
        tool.editor.paste("select 1")
        #expect(model.text == "SELECT\n  1")
        #expect(tool.status?.text == "1 条语句 · 2 行 · 10 B")
        tool.editor.pane.undoManager.undo()
        #expect(model.text == "select 1")
        #expect(tool.actions.map(\.id) == ["format", "minify", "case", "copy"])
        let color = tool.editor.pane.textView.textStorage!.attribute(.foregroundColor, at: 0, effectiveRange: nil) as? NSColor
        #expect(color == .systemPurple)
    }

    @Test func invalidIsLeftAloneAndFindWorks() {
        let model = tempSQLModel()
        let tool = SQLTool(model: model)
        tool.editor.paste("select 'oops")
        #expect(model.text == "select 'oops")
        #expect(tool.status?.isError == true)
        #expect(tool.actions.first?.isEnabled == false)
        tool.editor.find.open(replace: false)
        tool.editor.find.query = "oops"
        #expect(tool.editor.find.matches.count == 1)
    }

    @Test func caseToggleAppliesImmediatelyAndUndoes() {
        let model = tempSQLModel()
        let tool = SQLTool(model: model)
        tool.editor.pane.undoManager.groupsByEvent = false
        tool.editor.paste("select 1 from t")
        let upper = model.text
        tool.actions.first { $0.id == "case" }!.run()
        #expect(model.text == upper.lowercased())
        tool.editor.pane.undoManager.undo()
        #expect(model.text == upper)
    }
}
