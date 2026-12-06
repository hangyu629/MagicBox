import SwiftUI

struct JSONView: View {
    let tool: JSONTool

    var body: some View {
        EditorView(editor: tool.editor)
            .overlay(alignment: .topTrailing) {
                FindBarHost(find: tool.editor.find, trailingInset: tool.extract.isShown ? 384 : 0)
            }
            .overlay(alignment: .topTrailing) {
                if tool.extract.isShown {
                    ExtractPanel(tool: tool, model: tool.extract)
                        .padding(.top, 8)
                        .padding(.trailing, 18)
                        .transition(.opacity.combined(with: .offset(y: -8)))
                }
            }
            .animation(Motion.reduceMotion ? nil : Motion.standard, value: tool.extract.isShown)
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

private struct EditorView: NSViewRepresentable {
    let editor: EditorController

    func makeNSView(context: Context) -> NSScrollView {
        DispatchQueue.main.async { editor.textView.window?.makeFirstResponder(editor.textView) }
        return editor.scrollView
    }

    func updateNSView(_ view: NSScrollView, context: Context) {}
}
