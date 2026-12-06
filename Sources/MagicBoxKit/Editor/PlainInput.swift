import SwiftUI

/// 不做任何字符替换的多行输入框：摘要、编解码对每个字节都敏感。
struct PlainInput: NSViewRepresentable {
    @Binding var text: String
    var editable = true

    final class Coordinator: NSObject, NSTextViewDelegate {
        var parent: PlainInput
        init(_ parent: PlainInput) { self.parent = parent }

        func textDidChange(_ notification: Notification) {
            guard let view = notification.object as? NSTextView, !view.hasMarkedText() else { return }
            parent.text = view.string
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> NSScrollView {
        let scrollView = CodeTextView.scrollableTextView()
        let view = scrollView.documentView as! CodeTextView
        view.configure()
        view.delegate = context.coordinator
        view.onPaste = { [weak view] in
            if let view { view.insertText($0, replacementRange: view.selectedRange()) }
        }
        view.textContainerInset = NSSize(width: 6, height: 8)
        view.string = text
        view.isEditable = editable
        scrollView.drawsBackground = false
        return scrollView
    }

    func updateNSView(_ scrollView: NSScrollView, context: Context) {
        context.coordinator.parent = self
        guard let view = scrollView.documentView as? NSTextView, !view.hasMarkedText() else { return }
        // 按字节比较：String 的 == 会忽略组合字符写法差异
        if !view.string.utf8.elementsEqual(text.utf8) { view.string = text }
    }
}
