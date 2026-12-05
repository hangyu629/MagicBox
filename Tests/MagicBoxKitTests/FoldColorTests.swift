import AppKit
import Testing
@testable import MagicBoxKit

@MainActor @Suite struct FoldColorTests {
    @Test func textAfterALargeFoldKeepsColour() async throws {
        let model = tempModel()
        model.text = "{\n  \"big\": [\n" + Array(repeating: "    \"abcdefgh\",", count: 12_000).joined(separator: "\n")
            + "\n    1\n  ],\n  \"after\": \"tail\"\n}"
        let editor = EditorController(model: model)
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = editor.scrollView
        window.orderFront(nil)
        await editor.refreshTask?.value
        window.displayIfNeeded()
        editor.fold(toLevel: 1)
        window.displayIfNeeded()
        let at = (editor.textView.string as NSString).range(of: "\"tail\"").location
        let color = editor.textView.textStorage!.attribute(.foregroundColor, at: at, effectiveRange: nil) as? NSColor
        #expect(color == .systemRed)
        window.orderOut(nil)
    }
}
