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
}

public struct ToolAction: Identifiable {
    public let id, title: String
    public let shortcut: KeyboardShortcut?
    public let isEnabled: Bool
    public let run: @MainActor () -> Void

    public init(id: String, title: String, shortcut: KeyboardShortcut? = nil, isEnabled: Bool = true,
                run: @escaping @MainActor () -> Void) {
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

    public init(isError: Bool, text: String, onClick: (@MainActor () -> Void)? = nil) {
        self.isError = isError
        self.text = text
        self.onClick = onClick
    }
}

@MainActor public func searchTools(_ query: String, in tools: [any Tool]) -> [any Tool] {
    let q = query.trimmingCharacters(in: .whitespaces)
    guard !q.isEmpty else { return tools }
    return tools.filter { tool in
        ([tool.name] + tool.keywords).contains { $0.localizedCaseInsensitiveContains(q) }
    }
}
