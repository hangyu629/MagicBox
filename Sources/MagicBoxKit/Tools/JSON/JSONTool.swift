import AppKit
import JSONCore
import SwiftUI

@MainActor @Observable final class JSONTool: Tool {
    let id = "json"
    let name = "JSON"
    let symbol = "curlybraces"
    let keywords = ["json", "格式化", "压缩", "format", "minify"]

    enum Mode { case text, tree }

    let model: JSONModel
    private(set) var mode = Mode.text
    private(set) var tree: TreeModel?
    var selectedRow: String?
    private(set) var justCopied = false
    @ObservationIgnored private(set) lazy var editor = EditorController(model: model)

    init(model: JSONModel = JSONModel()) {
        self.model = model
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { model.flush() }
        }
    }

    func detect(_ text: String) -> Double {
        if (try? JSONParser.parse(text)) != nil { return 1 }
        let first = text.first { !$0.isWhitespace }
        return first == "{" || first == "[" ? 0.5 : 0
    }

    func makeView() -> AnyView { AnyView(JSONView(tool: self)) }

    /// 结构视图只在内容合法时可进。
    func show(_ new: Mode) {
        if new == .tree {
            guard let root = model.root else { return }
            tree = TreeModel(root: root)
            selectedRow = nil
        }
        mode = new
    }

    func toggle(_ id: String) { tree?.toggle(id) }

    private var selection: TreeRow? {
        mode == .tree ? tree?.rows.first { $0.id == selectedRow } : nil
    }

    var actions: [ToolAction] {
        let copy = ToolAction(id: "copy", title: justCopied ? "已复制 ✓" : "复制 ⌘↩",
                              shortcut: KeyboardShortcut(.return, modifiers: .command),
                              isEnabled: !model.text.isEmpty) { [weak self] in
            guard let self else { return }
            self.copy(self.model.text)
        }
        if mode == .tree {
            let row = selection
            return [
                ToolAction(id: "copyPath", title: "复制路径", isEnabled: row != nil) { [weak self] in
                    if let row { self?.copy(row.path) }
                },
                ToolAction(id: "copyValue", title: "复制值", isEnabled: row != nil) { [weak self] in
                    if let row { self?.copy(self?.tree?.valueText(row.id) ?? "") }
                },
                copy,
            ]
        }
        let valid = model.root != nil
        return [
            ToolAction(id: "format", title: "格式化",
                       shortcut: KeyboardShortcut("f", modifiers: [.command, .shift]), isEnabled: valid) { [weak self] in
                self?.editor.transform { JSONFormatter.format($0, indent: $1) }
            },
            ToolAction(id: "minify", title: "压缩",
                       shortcut: KeyboardShortcut("m", modifiers: [.command, .shift]), isEnabled: valid) { [weak self] in
                self?.editor.transform { node, _ in JSONFormatter.minify(node) }
            },
            copy,
        ]
    }

    var status: ToolStatus? {
        guard !model.text.isEmpty else { return nil }
        if let selection { return ToolStatus(isError: false, text: "路径 \(selection.path)") }
        switch model.document {
        case nil:
            let blank = model.text.allSatisfy(\.isWhitespace)
            return blank ? nil : ToolStatus(isError: false, text: "处理中…")
        case .success:
            let lines = model.text.utf16.reduce(1) { $1 == 0x0A ? $0 + 1 : $0 }
            return ToolStatus(isError: false, text: "有效的 JSON · \(lines) 行 · \(Self.size(model.text.utf8.count))")
        case .failure(let error):
            return ToolStatus(isError: true, text: "第 \(error.line) 行第 \(error.column) 列：\(error.message)") { [weak self] in
                self?.editor.jump(to: error.offset)
            }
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
