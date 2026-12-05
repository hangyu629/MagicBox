import AppKit
import JSONCore
import Testing
@testable import MagicBoxKit

@MainActor @Suite struct RepairUITests {
    private let broken = #"{"d":"{"a":1}"}"#

    @Test func statusOffersFixAndSingleUndoRestores() async {
        let model = tempModel()
        let tool = JSONTool(model: model)
        tool.editor.undoManager.groupsByEvent = false
        await tool.editor.paste(broken).value
        await tool.editor.refreshTask?.value
        #expect(model.text == broken)
        #expect(tool.status?.fix?.title == "修复")
        await tool.editor.applyRepair().value
        #expect(model.text == "{\n  \"d\": {\n    \"a\": 1\n  }\n}")
        tool.editor.undoManager.undo()
        #expect(model.text == broken)
    }

    @Test func formatAndPasteExpandNested() async {
        let model = tempModel()
        let tool = JSONTool(model: model)
        tool.editor.undoManager.groupsByEvent = false
        let raw = #"{"d":"[1]"}"#
        let expanded = "{\n  \"d\": [\n    1\n  ]\n}"
        await tool.editor.paste(raw).value
        #expect(model.text == expanded)
        tool.editor.undoManager.undo()
        #expect(model.text == raw)
        await tool.editor.refreshTask?.value
        await tool.editor.format().value
        #expect(model.text == expanded)
        #expect(!tool.actions.contains { $0.id == "expand" })
    }

    @Test func noFixWhenUnfixable() async {
        let model = tempModel()
        model.text = "{oops"
        let tool = JSONTool(model: model)
        await tool.editor.refreshTask?.value
        #expect(tool.status?.isError == true)
        #expect(tool.status?.fix == nil)
    }

    @Test func errorCharacterIsMarked() async {
        let model = tempModel()
        model.text = "{\"a\":x}"
        let editor = EditorController(model: model)
        await editor.refreshTask?.value
        let storage = editor.textView.textStorage!
        #expect(storage.attribute(.underlineStyle, at: 5, effectiveRange: nil) != nil)
        #expect(storage.attribute(.underlineStyle, at: 4, effectiveRange: nil) == nil)
    }
}
