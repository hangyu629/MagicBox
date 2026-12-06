import SwiftUI

@MainActor @Observable final class CodecTool: Tool {
    let id = "codec"
    let name = "编解码"
    let symbol = "arrow.2.squarepath"
    let keywords = ["encode", "decode", "编码", "解码", "base64", "url", "unicode", "转义", "html"]

    var input: String { didSet { defaults.set(input, forKey: "codec.input") } }
    var encoding = false {
        didSet { if encoding, codec == nil { codec = .url } }
    }
    /// nil 表示解码时自动识别。
    var codec: Codec?
    let feedback = CopyFeedback()
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        input = defaults.string(forKey: "codec.input") ?? ""
    }

    private var result: (output: String?, chain: [Codec]) {
        guard !input.isEmpty else { return ("", []) }
        if encoding { return ((codec ?? .url).encode(input), [codec ?? .url]) }
        if let codec { return (codec.decode(input), [codec]) }
        let auto = Codec.autoDecode(input)
        return (auto.output, auto.chain)
    }

    var output: String { result.output ?? "" }

    func useOutput() {
        let value = output
        if !value.isEmpty { input = value }
    }

    func detect(_ text: String) -> Double {
        text.utf8.count > 200_000 || Codec.autoDecode(text).chain.isEmpty ? 0 : 0.6
    }
    func accept(_ text: String) { input = text }
    func makeView() -> AnyView { AnyView(CodecView(tool: self)) }

    var actions: [ToolAction] {
        let usable = !output.isEmpty
        return [
            ToolAction(id: "reuse", title: "结果作输入", isEnabled: usable) { [weak self] in self?.useOutput() },
            ToolAction(id: "clear", title: "清空", isEnabled: !input.isEmpty) { [weak self] in self?.input = "" },
            ToolAction(id: "copy", title: feedback.id == "output" ? "已复制 ✓" : "复制 ⌘↩",
                       shortcut: KeyboardShortcut(.return, modifiers: .command), isEnabled: usable) { [weak self] in
                if let self { feedback.copy(output, id: "output") }
            },
        ]
    }

    var status: ToolStatus? {
        guard !input.isEmpty else { return nil }
        let (value, chain) = result
        guard value != nil else { return ToolStatus(isError: true, text: "按 \(chain.first?.rawValue ?? "") 解不开") }
        if chain.isEmpty { return ToolStatus(isError: false, text: "没有识别出编码，原样显示；可手动指定类型") }
        return ToolStatus(isError: false,
                          text: "已\(encoding ? "编码" : "解码")：" + chain.map(\.rawValue).joined(separator: " → "))
    }
}
