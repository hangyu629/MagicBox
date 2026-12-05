import AppKit
import Testing
@testable import MagicBoxKit

@MainActor @Suite struct FindTests {
    private func make(_ text: String) -> (EditorController, FindController) {
        let model = tempModel()
        model.text = text
        let editor = EditorController(model: model)
        editor.undoManager.groupsByEvent = false
        return (editor, editor.find)
    }

    @Test func caseInsensitiveMatchesAndWrappingNavigation() {
        let (_, find) = make("[\"Ab\",\"ab\",\"😀AB\"]")
        find.open(replace: false)
        find.query = "ab"
        #expect(find.matches.map(\.location) == [2, 7, 14])
        #expect(find.position == "1/3")
        find.previous()
        #expect(find.position == "3/3")
        find.next()
        #expect(find.position == "1/3")
        find.query = "zz"
        #expect(find.position == "无结果")
        find.next()
    }

    @Test func matchesAreMarkedAndClearedOnClose() {
        let (editor, find) = make("[\"ab\",\"ab\"]")
        find.open(replace: false)
        find.query = "ab"
        let storage = editor.textView.textStorage!
        #expect(storage.attribute(.backgroundColor, at: 2, effectiveRange: nil) != nil)
        #expect(storage.attribute(.backgroundColor, at: 7, effectiveRange: nil) != nil)
        find.close()
        #expect(storage.attribute(.backgroundColor, at: 7, effectiveRange: nil) == nil)
        #expect(editor.textView.selectedRange() == NSRange(location: 2, length: 2))
    }

    @Test func replaceOneAdvancesAndUndoes() {
        let (editor, find) = make("a a a")
        find.open(replace: true)
        find.query = "a"
        find.replacement = "aa"
        find.replaceCurrent()
        #expect(editor.model.text == "aa a a")
        #expect(find.current.map { find.matches[$0].location } == 3)
        editor.undoManager.undo()
        #expect(editor.model.text == "a a a")
    }

    @Test func replaceAllIsOneUndoAndTreatsTextLiterally() {
        let (editor, find) = make("x.y X.Y xzy")
        find.open(replace: true)
        find.query = "x.y"
        find.replacement = "$0"
        find.replaceAll()
        #expect(editor.model.text == "$0 $0 xzy")
        editor.undoManager.undo()
        #expect(editor.model.text == "x.y X.Y xzy")
    }

    @Test func editingTextRefreshesMatches() {
        let (editor, find) = make("a")
        find.open(replace: false)
        find.query = "a"
        editor.replace(NSRange(location: 1, length: 0), with: "a")
        #expect(find.matches.count == 2)
    }

    @Test func revealsMatchInsideFold() async {
        let (editor, find) = make("{\n  \"k\": [\n    \"needle\"\n  ]\n}")
        await editor.refreshTask?.value
        editor.toggleFold(openLine: 2)
        #expect(!editor.folding.folded.isEmpty)
        find.open(replace: false)
        find.query = "needle"
        #expect(editor.folding.folded.isEmpty)
    }
}
