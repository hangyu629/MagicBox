import SwiftUI

/// 一个工具要接入应用，只需实现这个协议并在 `ToolRegistry` 里登记。
@MainActor public protocol Tool: AnyObject, Identifiable {
    var id: String { get }
    var name: String { get }
    var symbol: String { get }
    var keywords: [String] { get }
    /// 给定一段文本，返回它像不像本工具内容的置信度（0...1）。
    func detect(_ text: String) -> Double
    func makeView() -> AnyView
    /// 显示在底部悬浮条上的动作。
    var actions: [ToolAction] { get }
    var status: ToolStatus? { get }
    /// 从外部带内容跳转进来（如 Alfred 带剪贴板）。
    func accept(_ text: String)
}

extension Tool {
    public func accept(_ text: String) {}
}

public struct ToolAction: Identifiable {
    public let id, title: String
    public let shortcut: KeyboardShortcut?
    public let isEnabled: Bool
    public let run: @MainActor () -> Void
    /// 非空时按钮点开成菜单。
    public let menu: [ToolAction]

    public init(id: String, title: String, shortcut: KeyboardShortcut? = nil, isEnabled: Bool = true,
                menu: [ToolAction] = [], run: @escaping @MainActor () -> Void = {}) {
        self.menu = menu
        self.id = id
        self.title = title
        self.shortcut = shortcut
        self.isEnabled = isEnabled
        self.run = run
    }
}

public struct ToolStatus {
    public let isError: Bool
    public let text: String
    public let onClick: (@MainActor () -> Void)?
    /// 状态旁的补救按钮。
    public let fix: ToolAction?
    /// 靠右显示的附加信息，点击执行。
    public let detail: ToolAction?

    public init(isError: Bool, text: String, onClick: (@MainActor () -> Void)? = nil,
                fix: ToolAction? = nil, detail: ToolAction? = nil) {
        self.detail = detail
        self.isError = isError
        self.text = text
        self.onClick = onClick
        self.fix = fix
    }
}

@MainActor public func searchTools(_ query: String, in tools: [any Tool]) -> [any Tool] {
    let q = query.trimmingCharacters(in: .whitespaces)
    guard !q.isEmpty else { return tools }
    return tools.filter { tool in
        ([tool.name] + tool.keywords).contains { $0.localizedCaseInsensitiveContains(q) }
    }
}
