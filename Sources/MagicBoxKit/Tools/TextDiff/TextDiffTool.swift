import AppKit
import SwiftUI

@MainActor @Observable final class TextDiffTool: Tool {
    let id = "text-diff"
    let name = "Text Diff"
    let symbol = "plus.forwardslash.minus"
    let keywords = ["diff", "对比", "比较", "文本", "compare"]

    let model: DiffModel
    @ObservationIgnored private(set) lazy var editor = DiffEditorController(model: model)

    init(model: DiffModel = DiffModel()) {
        self.model = model
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { model.flush() }
        }
    }

    /// 左侧空就填左侧，否则填右侧。
    func accept(_ text: String) {
        (editor.left.text.isEmpty ? editor.left : editor.right).setText(text)
    }

    func detect(_ text: String) -> Double { 0 }

    func makeView() -> AnyView { AnyView(TextDiffView(tool: self)) }

    var actions: [ToolAction] {
        let different = !model.result.hunks.isEmpty
        let hasText = !model.left.isEmpty || !model.right.isEmpty
        return [
            ToolAction(id: "previous", title: "上一处",
                       shortcut: KeyboardShortcut(.upArrow, modifiers: [.command, .option]),
                       isEnabled: different) { [weak self] in self?.editor.move(-1) },
            ToolAction(id: "next", title: "下一处",
                       shortcut: KeyboardShortcut(.downArrow, modifiers: [.command, .option]),
                       isEnabled: different) { [weak self] in self?.editor.move(1) },
            ToolAction(id: "swap", title: "交换", isEnabled: hasText) { [weak self] in self?.editor.swap() },
            ToolAction(id: "whitespace", title: model.ignoreWhitespace ? "忽略空白 ✓" : "忽略空白") { [weak self] in
                self?.editor.toggleWhitespace()
            },
            ToolAction(id: "clear", title: "清空", isEnabled: hasText) { [weak self] in self?.editor.clear() },
        ]
    }

    var status: ToolStatus? {
        guard !model.left.isEmpty || !model.right.isEmpty else { return nil }
        let result = model.result
        if result.hunks.isEmpty { return ToolStatus(isError: false, text: "两侧相同") }
        var text = "新增 \(result.added) 行 · 删除 \(result.removed) 行 · 修改 \(result.changed) 行"
        if result.truncated { text += " · 差异过大，未逐行匹配" }
        return ToolStatus(isError: false, text: text)
    }
}
