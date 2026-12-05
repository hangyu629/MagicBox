import SwiftUI

struct JSONView: View {
    let tool: JSONTool

    var body: some View {
        Group {
            if tool.mode == .tree {
                TreeView(tool: tool)
            } else {
                EditorView(editor: tool.editor)
                    .overlay {
                        if tool.model.text.isEmpty {
                            Text("粘贴 JSON 即可开始")
                                .font(.title3)
                                .foregroundStyle(.tertiary)
                                .allowsHitTesting(false)
                        }
                    }
            }
        }
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                modeButton("文本", .text, key: "1")
                modeButton("结构", .tree, key: "2").disabled(tool.model.root == nil)
            }
        }
    }

    private func modeButton(_ title: String, _ mode: JSONTool.Mode, key: KeyEquivalent) -> some View {
        Toggle(title, isOn: Binding(get: { tool.mode == mode }, set: { _ in tool.show(mode) }))
            .keyboardShortcut(key)
            .help("\(title)视图 ⌘\(String(key.character))")
    }
}

private struct EditorView: NSViewRepresentable {
    let editor: EditorController

    func makeNSView(context: Context) -> NSScrollView {
        DispatchQueue.main.async { editor.textView.window?.makeFirstResponder(editor.textView) }
        return editor.scrollView
    }

    func updateNSView(_ view: NSScrollView, context: Context) {}
}
