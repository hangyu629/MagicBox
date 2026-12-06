import SwiftUI

@MainActor @Observable final class URLTool: Tool {
    let id = "url"
    let name = "URL 解析"
    let symbol = "link"
    let keywords = ["url", "链接", "参数", "query", "link"]

    var input: String { didSet { defaults.set(input, forKey: "url.input") } }
    private(set) var history: [String] = []
    let feedback = CopyFeedback()
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        input = defaults.string(forKey: "url.input") ?? ""
    }

    var parts: URLParts? { URLParts.parse(input) }

    /// 点进参数里嵌套的链接。
    func open(_ link: String) {
        history.append(input)
        input = link
    }

    func back() {
        if let last = history.popLast() { input = last }
    }

    /// 按出现顺序；重名参数合成数组。
    var parametersJSON: String {
        var order: [String] = [], values: [String: [String]] = [:]
        for parameter in parts?.parameters ?? [] {
            if values[parameter.name] == nil { order.append(parameter.name) }
            values[parameter.name, default: []].append(parameter.value)
        }
        func quote(_ s: String) -> String {
            let data = try? JSONSerialization.data(withJSONObject: s, options: [.fragmentsAllowed, .withoutEscapingSlashes])
            return data.map { String(decoding: $0, as: UTF8.self) } ?? "\"\""
        }
        let lines = order.map { name in
            let list = values[name] ?? []
            let value = list.count == 1 ? quote(list[0])
                : "[\n" + list.map { "    " + quote($0) }.joined(separator: ",\n") + "\n  ]"
            return "  \(quote(name)): \(value)"
        }
        return "{\n" + lines.joined(separator: ",\n") + "\n}"
    }

    func detect(_ text: String) -> Double {
        let text = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return (text.hasPrefix("http://") || text.hasPrefix("https://")) && URLParts.parse(text) != nil ? 0.9 : 0
    }

    func accept(_ text: String) {
        history = []
        input = text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func makeView() -> AnyView { AnyView(URLToolView(tool: self)) }

    var actions: [ToolAction] {
        [
            ToolAction(id: "back", title: "返回", isEnabled: !history.isEmpty) { [weak self] in self?.back() },
            ToolAction(id: "clear", title: "清空", isEnabled: !input.isEmpty) { [weak self] in
                self?.input = ""
                self?.history = []
            },
            ToolAction(id: "json", title: feedback.id == "json" ? "已复制 ✓" : "复制参数 JSON ⌘↩",
                       shortcut: KeyboardShortcut(.return, modifiers: .command),
                       isEnabled: parts?.parameters.isEmpty == false) { [weak self] in
                if let self { feedback.copy(parametersJSON, id: "json") }
            },
        ]
    }

    var status: ToolStatus? {
        guard !input.isEmpty else { return nil }
        guard let parts else { return ToolStatus(isError: true, text: "看起来不是链接") }
        return ToolStatus(isError: false, text: "\(parts.parameters.count) 个参数")
    }
}
