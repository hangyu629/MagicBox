import AppKit
import JSONCore
import SwiftUI

@MainActor @Observable final class JSONTool: Tool {
    let id = "json"
    let name = "JSON"
    let symbol = "curlybraces"
    let keywords = ["json", "格式化", "压缩", "format", "minify"]

    let model: JSONModel
    private(set) var justCopied = false
    @ObservationIgnored private(set) lazy var editor = EditorController(model: model)
    @ObservationIgnored private(set) lazy var extract = ExtractModel(model: model) { [unowned self] in editor.select($0) }

    init(model: JSONModel = JSONModel()) {
        self.model = model
        model.onValidated = { [weak self] in self?.extract.refresh() }
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { model.flush() }
        }
    }

    func accept(_ text: String) {
        editor.textView.setSelectedRange(NSRange(location: 0, length: editor.textView.string.utf16.count))
        editor.paste(text)
    }

    func detect(_ text: String) -> Double {
        // 单个数字、字符串虽然合法，但多半不是想当 JSON 看
        if let node = try? JSONParser.parse(text) {
            switch node.kind {
            case .object, .array: return 1
            default: return 0.1
            }
        }
        let first = text.first { !$0.isWhitespace }
        return first == "{" || first == "[" ? 0.5 : 0
    }

    func makeView() -> AnyView { AnyView(JSONView(tool: self)) }

    var actions: [ToolAction] {
        let copy = ToolAction(id: "copy", title: justCopied ? "已复制 ✓" : "复制 ⌘↩",
                              shortcut: KeyboardShortcut(.return, modifiers: .command),
                              isEnabled: !model.text.isEmpty) { [weak self] in
            guard let self else { return }
            self.copy(self.model.text)
        }
        let valid = model.root != nil
        return [
            ToolAction(id: "format", title: "格式化",
                       shortcut: KeyboardShortcut("f", modifiers: [.command, .shift]), isEnabled: valid) { [weak self] in
                self?.editor.format()
            },
            ToolAction(id: "minify", title: "压缩",
                       shortcut: KeyboardShortcut("m", modifiers: [.command, .shift]), isEnabled: valid) { [weak self] in
                self?.editor.transform { node, _ in JSONFormatter.minify(node) }
            },
            ToolAction(id: "extract", title: "提取字段", shortcut: KeyboardShortcut("e", modifiers: [.command, .shift]),
                       isEnabled: valid) { [weak self] in self?.toggleExtract() },
            ToolAction(id: "fold", title: "折叠", isEnabled: valid, menu: levels),
            copy,
        ]
    }

    private var levels: [ToolAction] {
        let items: [(String, String, Int?, KeyEquivalent)] = [
            ("level1", "展开到第 1 层", 1, "1"), ("level2", "展开到第 2 层", 2, "2"),
            ("level3", "展开到第 3 层", 3, "3"), ("levelAll", "全部展开", nil, "0"),
        ]
        return items.map { id, title, level, key in
            ToolAction(id: id, title: title, shortcut: KeyboardShortcut(key, modifiers: [.command, .option])) { [weak self] in
                self?.editor.fold(toLevel: level)
            }
        }
    }

    private var pathDetail: ToolAction? {
        guard let root = model.root else { return nil }
        let path = JSONStructure.path(at: model.cursor, in: root)
        guard path != "$" else { return nil }
        return ToolAction(id: "path", title: path) { [weak self] in self?.copy(path) }
    }

    /// 面板开着就关；没开就打开，编辑区里选中的字段名自动填入。
    func toggleExtract() {
        if extract.isShown { extract.close(); return }
        let range = editor.textView.selectedRange()
        let selected = range.length > 0 ? (editor.textView.string as NSString).substring(with: range) : nil
        extract.open(prefill: selected)
    }

    var status: ToolStatus? {
        guard !model.text.isEmpty else { return nil }
        switch model.document {
        case nil:
            let blank = model.text.allSatisfy(\.isWhitespace)
            return blank ? nil : ToolStatus(isError: false, text: "处理中…")
        case .success:
            return ToolStatus(isError: false, text: "有效的 JSON · \(model.lineCount) 行 · \(Self.size(model.byteCount))",
                              detail: pathDetail)
        case .failure(let error):
            let fix = model.repaired == nil ? nil : ToolAction(id: "repair", title: "修复") { [weak self] in
                self?.editor.applyRepair()
            }
            return ToolStatus(isError: true, text: "第 \(error.line) 行第 \(error.column) 列：\(error.message)",
                              onClick: { [weak self] in self?.editor.jump(to: error.offset) }, fix: fix)
        }
    }

    private static func size(_ bytes: Int) -> String {
        if bytes < 1024 { "\(bytes) B" }
        else if bytes < 1_048_576 { String(format: "%.1f KB", Double(bytes) / 1024) }
        else { String(format: "%.1f MB", Double(bytes) / 1_048_576) }
    }

    func copy(_ string: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(string, forType: .string)
        justCopied = true
        Task {
            try? await Task.sleep(for: .milliseconds(1200))
            justCopied = false
        }
    }
}
