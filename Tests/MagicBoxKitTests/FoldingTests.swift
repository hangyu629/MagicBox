import AppKit
import Testing
@testable import MagicBoxKit

private let text = "{\n  \"a\": [\n    1,\n    {\n      \"x\": 1\n    }\n  ],\n  \"b\": {\n    \"c\": 2\n  }\n}"
// 行: 1 {  2 "a": [  3 1,  4 {  5 "x"  6 }  7 ],  8 "b": {  9 "c"  10 }  11 }

@MainActor private func makeEditor(_ source: String = text) async -> EditorController {
    let model = tempModel()
    model.text = source
    let editor = EditorController(model: model)
    await editor.refreshTask?.value
    return editor
}

@MainActor private func visibleLines(_ editor: EditorController) -> [Int] {
    let manager = editor.textView.textLayoutManager!
    let content = manager.textContentManager!
    var lines: [Int] = []
    manager.ensureLayout(for: manager.documentRange)
    manager.enumerateTextLayoutFragments(from: manager.documentRange.location, options: [.ensuresLayout]) {
        lines.append(editor.line(at: content.offset(from: content.documentRange.location, to: $0.rangeInElement.location)))
        return true
    }
    return lines
}

@MainActor @Suite struct FoldingTests {
    @Test func foldHidesInnerAndCloseLines() async {
        let editor = await makeEditor()
        editor.folding.toggle(openLine: 2)
        #expect((1...11).filter(editor.folding.isHidden) == [3, 4, 5, 6, 7])
        #expect(visibleLines(editor) == [1, 2, 8, 9, 10, 11])
        editor.folding.toggle(openLine: 2)
        #expect(visibleLines(editor) == Array(1...11))
    }

    @Test func placeholderText() async {
        let editor = await makeEditor()
        editor.folding.toggle(openLine: 2)
        editor.folding.toggle(openLine: 8)
        #expect(editor.folding.placeholder(forOpenLine: 2) == "… 2 项 ],")
        #expect(editor.folding.placeholder(forOpenLine: 8) == "… 1 项 }")
        #expect(editor.folding.placeholder(forOpenLine: 4) == nil)
    }

    @Test func nestedFoldStaysAfterOuterReopen() async {
        let editor = await makeEditor()
        editor.folding.toggle(openLine: 4)
        editor.folding.toggle(openLine: 2)
        editor.folding.toggle(openLine: 2)
        #expect((1...11).filter(editor.folding.isHidden) == [5, 6])
    }

    @Test func editUnfoldsAll() async {
        let editor = await makeEditor()
        editor.folding.toggle(openLine: 2)
        editor.textView.insertText(" ", replacementRange: NSRange(location: 1, length: 0))
        #expect((1...12).filter(editor.folding.isHidden).isEmpty)
    }

    @Test func copyAllIncludesFoldedText() async {
        let editor = await makeEditor()
        editor.folding.toggle(openLine: 1)
        editor.textView.selectAll(nil)
        let board = NSPasteboard.withUniqueName()
        _ = editor.textView.writeSelection(to: board, types: editor.textView.writablePasteboardTypes)
        #expect(board.string(forType: .string) == text)
        #expect(editor.folding.isHidden(line: 2))
    }

    @Test func horizontalCaretSkipsHiddenText() async {
        let editor = await makeEditor()
        editor.folding.toggle(openLine: 2)
        let endOfLine2 = editor.lineStarts[2] - 1
        editor.textView.setSelectedRange(NSRange(location: endOfLine2, length: 0))
        editor.textView.moveRight(nil)
        #expect(editor.textView.selectedRange().location == editor.lineStarts[7])
        editor.textView.moveLeft(nil)
        #expect(editor.textView.selectedRange().location == endOfLine2)
    }

    @Test func selectingHiddenMatchUnfolds() async {
        let editor = await makeEditor()
        editor.folding.toggle(openLine: 2)
        editor.textView.setSelectedRange((text as NSString).range(of: "\"x\""))
        #expect(!editor.folding.isHidden(line: 5))
    }

    @Test func jumpUnfolds() async {
        let editor = await makeEditor()
        editor.folding.toggle(openLine: 2)
        editor.jump(to: editor.lineStarts[4])
        #expect(!editor.folding.isHidden(line: 5))
    }

    @Test func linesSharedWithOtherContentAreNotFoldable() async {
        let editor = await makeEditor("[{\n\"a\":1\n}, {\n\"b\":2\n}]")
        #expect(editor.folding.regions.isEmpty)
    }

    @Test func clickingRulerTogglesFold() async {
        _ = NSApplication.shared
        let editor = await makeEditor()
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 480, height: 400),
                              styleMask: [.titled], backing: .buffered, defer: true)
        window.contentView = editor.scrollView
        window.layoutIfNeeded()
        let manager = editor.textView.textLayoutManager!
        manager.ensureLayout(for: manager.documentRange)
        let second = manager.textContentManager!.location(manager.documentRange.location, offsetBy: editor.lineStarts[1])!
        let frame = manager.textLayoutFragment(for: second)!.layoutFragmentFrame
        let inText = NSPoint(x: 0, y: frame.midY + editor.textView.textContainerOrigin.y)
        let event = NSEvent.mouseEvent(with: .leftMouseDown, location: editor.textView.convert(inText, to: nil),
                                       modifierFlags: [], timestamp: 0, windowNumber: window.windowNumber,
                                       context: nil, eventNumber: 0, clickCount: 1, pressure: 1)!
        editor.scrollView.verticalRulerView!.mouseDown(with: event)
        #expect(editor.folding.folded == [2])
    }
}
