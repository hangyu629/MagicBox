import AppKit
import Testing
@testable import MagicBoxKit

@MainActor @Suite struct DiffFindTests {
    private func make(_ left: String, _ right: String) async -> (DiffEditorController, DiffModel) {
        let model = tempDiffModel()
        model.left = left
        model.right = right
        let editor = DiffEditorController(model: model)
        editor.left.undoManager.groupsByEvent = false
        editor.right.undoManager.groupsByEvent = false
        await editor.refresh().value
        editor.left.textView.setSelectedRange(NSRange(location: 0, length: 0))
        return (editor, model)
    }

    private func background(_ pane: LineEditor, _ at: Int) -> Any? {
        pane.textView.textStorage!.attribute(.backgroundColor, at: at, effectiveRange: nil)
    }

    @Test func searchesBothSidesLeftFirst() async {
        let (editor, _) = await make("ab\nz\nab", "ab")
        editor.find.open(replace: false)
        editor.find.query = "ab"
        #expect(editor.find.position == "1/3")
        #expect(background(editor.left, 0) != nil && background(editor.right, 0) != nil)
        editor.find.next()
        editor.find.next()
        #expect(editor.find.position == "3/3")
        // 重新对比不能抹掉查找高亮
        await editor.refresh().value
        #expect(background(editor.right, 0) != nil)
        editor.find.close()
        #expect(background(editor.left, 0) == nil)
        #expect(editor.right.textView.selectedRange() == NSRange(location: 0, length: 2))
    }

    @Test func replaceCurrentAndAll() async {
        let (editor, model) = await make("a 1", "a 2")
        editor.find.open(replace: true)
        editor.find.query = "a"
        editor.find.replacement = "b"
        editor.find.next()
        editor.find.replaceCurrent()
        #expect(model.left == "a 1" && model.right == "b 2")
        editor.find.replaceAll()
        #expect(model.left == "b 1" && model.right == "b 2")
        editor.left.undoManager.undo()
        #expect(model.left == "a 1")
    }

    @Test func typingRefreshesMatches() async {
        let (editor, _) = await make("a", "")
        editor.find.open(replace: false)
        editor.find.query = "a"
        editor.right.setText("aa")
        #expect(editor.find.matches.count == 3)
    }

    @Test func jumpingKeepsLineNumberGutterVisible() async {
        let model = tempDiffModel()
        model.left = "a\nneedle"
        model.right = "b\nneedle"
        let editor = DiffEditorController(model: model)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = editor.view
        window.orderFront(nil)
        window.layoutIfNeeded()
        await editor.refresh().value
        window.displayIfNeeded()
        let x = editor.left.scrollView.contentView.bounds.minX
        editor.find.open(replace: false)
        editor.find.query = "needle"
        #expect(editor.left.scrollView.contentView.bounds.minX == x)
        editor.move(1)
        #expect(editor.left.scrollView.contentView.bounds.minX == x)
        #expect(editor.right.scrollView.contentView.bounds.minX == x)
        window.orderOut(nil)
    }
}
