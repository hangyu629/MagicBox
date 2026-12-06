import SwiftUI

struct TextDiffView: View {
    let tool: TextDiffTool

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 0) {
                header("原文")
                header("新文本")
            }
            DiffEditorView(editor: tool.editor)
                .overlay(alignment: .topTrailing) { FindBarHost(find: tool.editor.find) }
        }
    }

    private func header(_ title: String) -> some View {
        Text(title)
            .font(.caption.weight(.medium))
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 4)
    }
}

private struct DiffEditorView: NSViewRepresentable {
    let editor: DiffEditorController

    func makeNSView(context: Context) -> NSStackView {
        DispatchQueue.main.async { editor.left.textView.window?.makeFirstResponder(editor.left.textView) }
        return editor.view
    }

    func updateNSView(_ view: NSStackView, context: Context) {}
}
