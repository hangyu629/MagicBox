import AppKit
import Testing
@testable import MagicBoxKit

@MainActor func tempDiffModel(_ directory: URL? = nil) -> DiffModel {
    DiffModel(directory: directory ?? FileManager.default.temporaryDirectory.appending(path: UUID().uuidString))
}

private func repeated(_ unit: String, _ count: Int) -> String { String(repeating: unit, count: count) }

private let alignmentCases: [(String, String)] = [
    ("a\nb\nc", "x\ny\na\nb\nc"),
    ("a\nb\nc\nd", "a\nd"),
    ("a\nz", "a\n1\n2\n3\nz"),
    ("p\nq\na", "a"),
    // 长行换行后，两侧高度不同也要对齐
    (repeated("长句子 abc ", 60) + "\nz", "短\nz"),
    ("a\nshort\nz", "a\n" + repeated("word ", 120) + "\nz"),
    ("z", repeated("很长的新增行", 40) + "\nz"),
    ("a\nz", "a\n" + repeated("x", 500) + "\nz"),
]

@MainActor @Suite struct DiffEditorTests {
    private func make(_ left: String, _ right: String) async -> (TextDiffTool, NSWindow) {
        let model = tempDiffModel()
        model.left = left
        model.right = right
        let tool = TextDiffTool(model: model)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 900, height: 600),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = tool.editor.view
        window.orderFront(nil)
        await tool.editor.refresh().value
        window.layoutIfNeeded()
        window.displayIfNeeded()
        return (tool, window)
    }

    /// 相同的行在两侧必须处于同一高度，包括开头、中间、结尾有空位的情况。
    @Test(arguments: alignmentCases)
    func equalLinesAlign(left: String, right: String) async {
        let (tool, window) = await make(left, right)
        let rows = DiffEngine.compare(left, right, ignoreWhitespace: false).rows
        for row in rows where row.left != nil && row.right != nil {
            let l = tool.editor.left.lineTop(row.left!), r = tool.editor.right.lineTop(row.right!)
            #expect(abs(l - r) < 1, "行 \(row.left!)/\(row.right!)：\(l) vs \(r)")
        }
        #expect(tool.editor.left.textView.string == left)
        #expect(tool.editor.right.textView.string == right)
        #expect(tool.editor.left.textView.textLayoutManager != nil)
        window.orderOut(nil)
    }

    @Test func longLinesWrapButStayOneLine() async {
        let long = String(repeating: "很长的一行 ", count: 80)
        let (tool, window) = await make(long + "\nz", long + "\nz")
        let pane = tool.editor.left
        #expect(pane.lineStarts.count == 2)
        #expect(pane.lineTop(1) >= LineEditor.rowHeight * 2)
        #expect(pane.textView.frame.width <= pane.scrollView.contentView.bounds.width + 1)
        window.setContentSize(NSSize(width: 500, height: 600))
        window.layoutIfNeeded()
        await tool.editor.refresh().value
        #expect(abs(pane.lineTop(1) - tool.editor.right.lineTop(1)) < 1)
        window.orderOut(nil)
    }

    @Test func statusActionsSwapAndClear() async {
        let (tool, window) = await make("a\nb", "a\nc\nd")
        #expect(tool.status?.text == "新增 1 行 · 删除 0 行 · 修改 1 行")
        #expect(tool.actions.map(\.id) == ["previous", "next", "swap", "whitespace", "clear"])
        tool.editor.left.undoManager.groupsByEvent = false
        tool.editor.right.undoManager.groupsByEvent = false
        tool.editor.swap()
        await tool.editor.refresh().value
        #expect(tool.model.left == "a\nc\nd")
        #expect(tool.status?.text == "新增 0 行 · 删除 1 行 · 修改 1 行")
        tool.editor.clear()
        await tool.editor.refresh().value
        #expect(tool.model.left.isEmpty && tool.model.right.isEmpty)
        #expect(tool.status == nil)
        tool.editor.left.undoManager.undo()
        #expect(tool.model.left == "a\nc\nd")
        window.orderOut(nil)
    }

    @Test func typingUpdatesAndContentPersists() async {
        let dir = FileManager.default.temporaryDirectory.appending(path: UUID().uuidString)
        let model = tempDiffModel(dir)
        let tool = TextDiffTool(model: model)
        tool.editor.right.textView.insertText("new", replacementRange: NSRange(location: 0, length: 0))
        await tool.editor.refresh().value
        #expect(model.right == "new")
        #expect(tool.status?.text.contains("1 行") == true)
        model.flush()
        #expect(tempDiffModel(dir).right == "new")
    }
}
