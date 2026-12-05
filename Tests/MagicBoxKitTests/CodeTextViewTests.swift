import AppKit
import Testing
@testable import MagicBoxKit

@MainActor @Suite struct CodeTextViewTests {
    private func makeEditor(_ text: String = "") -> (EditorController, JSONModel) {
        let model = tempModel()
        model.text = text
        return (EditorController(model: model), model)
    }

    @Test func usesTextKit2() {
        let (editor, _) = makeEditor()
        #expect(editor.textView.textLayoutManager != nil)
    }

    @Test func pasteThenSingleUndoRestoresRaw() async {
        let (editor, model) = makeEditor()
        editor.undoManager.groupsByEvent = false
        await editor.paste(#"{"a":1}"#).value
        #expect(editor.textView.string == "{\n  \"a\": 1\n}")
        editor.undoManager.undo()
        #expect(editor.textView.string == #"{"a":1}"#)
        #expect(model.text == #"{"a":1}"#)
    }

    @Test func largePasteUndoesToRawThenToPrevious() async {
        let (editor, model) = makeEditor()
        editor.undoManager.groupsByEvent = false
        let raw = "[" + Array(repeating: "12345", count: 30_000).joined(separator: ",") + "]"
        await editor.paste(raw).value
        #expect(editor.textView.string.hasPrefix("[\n  12345,\n"))
        #expect(model.text == editor.textView.string)
        #expect(editor.textView.isEditable)
        editor.undoManager.undo()
        #expect(model.text == raw)
        editor.undoManager.undo()
        #expect(model.text == "")
        editor.undoManager.redo()
        editor.undoManager.redo()
        #expect(model.text.hasPrefix("[\n  12345,\n"))
    }

    @Test func partialPasteIsNotReformatted() async {
        let (editor, _) = makeEditor("[]")
        editor.textView.setSelectedRange(NSRange(location: 1, length: 0))
        await editor.paste("{\"a\":1}").value
        #expect(editor.textView.string == "[{\"a\":1}]")
    }

    @Test func invalidPasteLeftAlone() async {
        let (editor, _) = makeEditor()
        await editor.paste("{oops").value
        #expect(editor.textView.string == "{oops")
    }

    @Test func noSmartSubstitutions() {
        let view = makeEditor().0.textView
        #expect(!view.isAutomaticQuoteSubstitutionEnabled)
        #expect(!view.isAutomaticDashSubstitutionEnabled)
        #expect(!view.isAutomaticTextReplacementEnabled)
        #expect(!view.isAutomaticSpellingCorrectionEnabled)
        #expect(!view.smartInsertDeleteEnabled)
        #expect(!view.isRichText)
    }

    @Test func canonicallyEquivalentEditIsStillRecorded() {
        let (editor, model) = makeEditor("\"\u{E9}\"")
        editor.textView.insertText("e\u{301}", replacementRange: NSRange(location: 1, length: 1))
        #expect(Array(model.text.utf16) == Array("\"e\u{301}\"".utf16))
    }

    @Test func highlightSkippedWhileComposing() async {
        let (editor, model) = makeEditor("[]")
        let revision = model.revision
        editor.textView.setMarkedText("zhong", selectedRange: NSRange(location: 5, length: 0),
                                      replacementRange: NSRange(location: 1, length: 0))
        editor.textDidChange(Notification(name: NSText.didChangeNotification, object: editor.textView))
        #expect(editor.textView.hasMarkedText())
        #expect(model.revision == revision)
        #expect(!editor.highlight())
        editor.textView.unmarkText()
        editor.textDidChange(Notification(name: NSText.didChangeNotification, object: editor.textView))
        #expect(model.revision > revision)
    }

    @Test func actionsDisabledWhenInvalid() async {
        let model = tempModel()
        model.text = "{oops"
        let tool = JSONTool(model: model)
        await model.validate()
        let enabled = Dictionary(uniqueKeysWithValues: tool.actions.map { ($0.id, $0.isEnabled) })
        #expect(enabled["format"] == false)
        #expect(enabled["minify"] == false)
        #expect(enabled["copy"] == true)
        #expect(tool.status?.isError == true)
        #expect(tool.status?.text.hasPrefix("第 1 行第 2 列：") == true)
    }

    @Test func validStatusAndDetect() async {
        let model = tempModel()
        model.text = "[1,\n2]"
        let tool = JSONTool(model: model)
        await model.validate()
        #expect(tool.status?.text == "有效的 JSON · 2 行 · 6 B")
        #expect(tool.detect("[1]") == 1)
        #expect(tool.detect("{oops") == 0.5)
        #expect(tool.detect("hello") == 0)
    }
}

@MainActor @Suite struct JSONToolModeTests {
    @Test func treeModeNeedsValidJSON() async {
        let model = tempModel()
        model.text = "{oops"
        let tool = JSONTool(model: model)
        await model.validate()
        tool.show(.tree)
        #expect(tool.mode == .text)
        model.text = #"{"a":[1]}"#
        await model.validate()
        tool.show(.tree)
        #expect(tool.mode == .tree)
        tool.selectedRow = tool.tree?.rows.last?.id
        #expect(tool.status?.text == "路径 $.a[0]")
        #expect(tool.actions.map(\.id) == ["copyPath", "copyValue", "copy"])
        tool.show(.text)
        #expect(tool.actions.map(\.id) == ["format", "minify", "copy"])
    }
}
