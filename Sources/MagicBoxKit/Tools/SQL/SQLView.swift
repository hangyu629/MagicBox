import SwiftUI

struct SQLView: View {
    let tool: SQLTool

    var body: some View {
        SQLEditorView(editor: tool.editor)
            .overlay {
                if tool.model.text.isEmpty {
                    Text("粘贴 MySQL 语句即可开始")
                        .font(.title3)
                        .foregroundStyle(.tertiary)
                        .allowsHitTesting(false)
                }
            }
            .overlay(alignment: .topTrailing) { FindBarHost(find: tool.editor.find) }
    }
}

private struct SQLEditorView: NSViewRepresentable {
    let editor: SQLEditorController

    func makeNSView(context: Context) -> NSScrollView {
        DispatchQueue.main.async { editor.pane.textView.window?.makeFirstResponder(editor.pane.textView) }
        return editor.pane.scrollView
    }

    func updateNSView(_ view: NSScrollView, context: Context) {}
}
