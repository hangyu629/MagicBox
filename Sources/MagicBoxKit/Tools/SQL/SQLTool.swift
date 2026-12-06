import AppKit
import SwiftUI

@MainActor @Observable final class SQLTool: Tool {
    let id = "sql"
    let name = "SQL"
    let symbol = "cylinder.split.1x2"
    let keywords = ["sql", "mysql", "格式化", "压缩", "format"]

    let model: SQLModel
    private(set) var justCopied = false
    @ObservationIgnored private(set) lazy var editor = SQLEditorController(model: model)

    init(model: SQLModel = SQLModel()) {
        self.model = model
        NotificationCenter.default.addObserver(forName: NSApplication.willTerminateNotification,
                                               object: nil, queue: .main) { _ in
            MainActor.assumeIsolated { model.flush() }
        }
    }

    func accept(_ text: String) {
        editor.pane.textView.setSelectedRange(NSRange(location: 0, length: editor.pane.text.utf16.count))
        editor.paste(text)
    }

    /// 只看语句骨架，免得把 "select a seat" 这类普通英文当成 SQL。
    func detect(_ text: String) -> Double {
        let tokens = (try? SQLTokenizer.tokens(in: String(text.prefix(20_000)))) ?? []
        let words = tokens.filter { $0.kind != .comment }.map { $0.kind == .number ? "#" : $0.upper }
        guard let first = words.first, words.count > 1 else { return 0 }
        let second = words[1]
        let matches = switch first {
        case "SELECT": words.contains("FROM") || second == "#"
        case "WITH": words.contains("SELECT") && words.contains("AS")
        case "UPDATE": words.contains("SET")
        case "INSERT", "REPLACE": second == "INTO"
        case "DELETE": second == "FROM"
        case "CREATE", "ALTER", "DROP": ["TABLE", "INDEX", "VIEW", "DATABASE", "UNIQUE", "TEMPORARY"].contains(second)
        case "SHOW": ["TABLES", "DATABASES", "CREATE", "COLUMNS", "INDEX", "PROCESSLIST"].contains(second)
        case "EXPLAIN": second == "SELECT"
        default: false
        }
        return matches ? 0.85 : 0
    }

    func makeView() -> AnyView { AnyView(SQLView(tool: self)) }

    var actions: [ToolAction] {
        [
            ToolAction(id: "format", title: "格式化", shortcut: KeyboardShortcut("f", modifiers: [.command, .shift]),
                       isEnabled: model.isValid) { [weak self] in self?.editor.format() },
            ToolAction(id: "minify", title: "压缩", shortcut: KeyboardShortcut("m", modifiers: [.command, .shift]),
                       isEnabled: model.isValid) { [weak self] in self?.editor.minify() },
            ToolAction(id: "case", title: model.uppercase ? "关键字大写 ✓" : "关键字大写") { [weak self] in
                self?.model.uppercase.toggle()
                self?.editor.applyCase()
            },
            ToolAction(id: "copy", title: justCopied ? "已复制 ✓" : "复制 ⌘↩",
                       shortcut: KeyboardShortcut(.return, modifiers: .command),
                       isEnabled: !model.text.isEmpty) { [weak self] in self?.copy() },
        ]
    }

    var status: ToolStatus? {
        guard !model.text.isEmpty else { return nil }
        if let error = model.error {
            let before = model.text.utf16.prefix(error.offset)
            let line = before.reduce(1) { $1 == 0x0A ? $0 + 1 : $0 }
            let column = before.reversed().prefix { $0 != 0x0A }.count + 1
            return ToolStatus(isError: true, text: "第 \(line) 行第 \(column) 列：\(error.message)",
                              onClick: { [weak self] in self?.editor.jump(to: error.offset) })
        }
        let size = model.byteCount < 1024 ? "\(model.byteCount) B"
            : String(format: "%.1f KB", Double(model.byteCount) / 1024)
        return ToolStatus(isError: false, text: "\(model.statements) 条语句 · \(model.lineCount) 行 · \(size)")
    }

    private func copy() {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(model.text, forType: .string)
        justCopied = true
        Task {
            try? await Task.sleep(for: .milliseconds(1200))
            justCopied = false
        }
    }
}
