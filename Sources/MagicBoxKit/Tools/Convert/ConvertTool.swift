import SwiftUI

@MainActor @Observable final class ConvertTool: Tool {
    let id = "convert"
    let name = "格式转换"
    let symbol = "arrow.left.arrow.right"
    let keywords = ["yaml", "yml", "csv", "json", "转换", "convert"]

    var input: String { didSet { defaults.set(input, forKey: "convert.input"); update() } }
    var direction: Convert.Direction { didSet { defaults.set(direction.rawValue, forKey: "convert.direction"); update() } }
    var inferTypes = false { didSet { update() } }
    private(set) var output = ""
    private(set) var error: ConvertError?
    let feedback = CopyFeedback()
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        input = defaults.string(forKey: "convert.input") ?? ""
        direction = defaults.string(forKey: "convert.direction").flatMap(Convert.Direction.init) ?? .jsonToYAML
        update()
    }

    private func update() {
        error = nil
        output = ""
        guard !input.allSatisfy(\.isWhitespace) else { return }
        do {
            output = try Convert.run(direction, input, inferTypes: inferTypes)
        } catch let failure as ConvertError {
            error = failure
        } catch {
            self.error = ConvertError(message: "转换失败")
        }
    }

    /// 结果作输入，方向反过来。
    func reverse() {
        let result = output
        if !result.isEmpty { input = result }
        direction = direction.reversed
    }

    func detect(_ text: String) -> Double { 0 }

    /// 带内容进来时按内容挑方向。
    func accept(_ text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.hasPrefix("{") || trimmed.hasPrefix("[") {
            if direction != .jsonToCSV { direction = .jsonToYAML }
        } else {
            let first = trimmed.prefix { !$0.isNewline }
            direction = first.contains(",") && !first.contains(":") ? .csvToJSON : .yamlToJSON
        }
        input = text
    }

    func makeView() -> AnyView { AnyView(ConvertView(tool: self)) }

    var actions: [ToolAction] {
        let types = direction == .csvToJSON
            ? [ToolAction(id: "types", title: inferTypes ? "识别数字和布尔 ✓" : "识别数字和布尔") { [weak self] in
                self?.inferTypes.toggle()
            }] : []
        return types + [
            ToolAction(id: "reverse", title: "反向", isEnabled: !output.isEmpty) { [weak self] in self?.reverse() },
            ToolAction(id: "clear", title: "清空", isEnabled: !input.isEmpty) { [weak self] in self?.input = "" },
            ToolAction(id: "copy", title: feedback.id == "output" ? "已复制 ✓" : "复制 ⌘↩",
                       shortcut: KeyboardShortcut(.return, modifiers: .command),
                       isEnabled: !output.isEmpty) { [weak self] in
                if let self { feedback.copy(output, id: "output") }
            },
        ]
    }

    var status: ToolStatus? {
        if let error {
            return ToolStatus(isError: true, text: (error.line.map { "第 \($0) 行：" } ?? "") + error.message)
        }
        guard !output.isEmpty else { return nil }
        return ToolStatus(isError: false, text: "\(direction.title) · \(output.split(separator: "\n", omittingEmptySubsequences: false).count) 行")
    }
}
