import JSONCore
import SwiftUI

/// cURL 与表单双向同步。内容只在内存里：命令常带令牌，不落盘。
@MainActor @Observable final class CurlTool: Tool {
    let id = "curl"
    let name = "cURL"
    let symbol = "terminal"
    let keywords = ["curl", "请求", "http", "header", "请求头", "接口"]

    /// 用户输入或粘贴的命令文本。
    var curl = "" {
        didSet { if !syncing { parseText() } }
    }
    var request = CurlRequest() {
        didSet { if !syncing { regenerate() } }
    }
    private(set) var error: CurlError?
    let feedback = CopyFeedback()
    @ObservationIgnored private var syncing = false

    private func parseText() {
        guard !curl.allSatisfy(\.isWhitespace) else {
            error = nil
            return
        }
        syncing = true
        defer { syncing = false }
        do {
            request = try CurlParser.parse(curl)
            error = nil
        } catch let failure as CurlError {
            error = failure
        } catch {
            self.error = CurlError(message: "无法解析")
        }
    }

    private func regenerate() {
        syncing = true
        curl = request.build()
        syncing = false
        error = nil
    }

    func detect(_ text: String) -> Double {
        let trimmed = text.drop(while: { $0.isWhitespace || $0 == "$" }).drop(while: \.isWhitespace)
        return trimmed.hasPrefix("curl ") || trimmed.hasPrefix("curl\n") ? 0.95 : 0
    }

    func accept(_ text: String) { curl = text.trimmingCharacters(in: .whitespacesAndNewlines) }
    func makeView() -> AnyView { AnyView(CurlView(tool: self)) }

    private var bodyIsJSON: Bool { !request.body.isEmpty && (try? JSONParser.parse(request.body)) != nil }

    /// 多行的压成一行，一行的展开。
    func formatBody() {
        guard let node = try? JSONParser.parse(request.body) else { return }
        request.body = request.body.contains("\n") ? JSONFormatter.minify(node) : JSONFormatter.format(node, indent: 2)
    }

    func clear() {
        syncing = true
        request = CurlRequest()
        curl = ""
        error = nil
        syncing = false
    }

    var actions: [ToolAction] {
        let has = !request.url.isEmpty
        return [
            ToolAction(id: "format", title: request.body.contains("\n") ? "压缩请求体" : "格式化请求体",
                       isEnabled: bodyIsJSON) { [weak self] in self?.formatBody() },
            ToolAction(id: "redact", title: feedback.id == "redact" ? "已复制 ✓" : "脱敏复制", isEnabled: has) { [weak self] in
                if let self { feedback.copy(request.redacted().build(), id: "redact") }
            },
            ToolAction(id: "clear", title: "清空", isEnabled: !curl.isEmpty || has) { [weak self] in self?.clear() },
            ToolAction(id: "copy", title: feedback.id == "copy" ? "已复制 ✓" : "复制 ⌘↩",
                       shortcut: KeyboardShortcut(.return, modifiers: .command), isEnabled: has) { [weak self] in
                if let self { feedback.copy(curl, id: "copy") }
            },
        ]
    }

    var status: ToolStatus? {
        if let error { return ToolStatus(isError: true, text: error.message) }
        guard !request.url.isEmpty else { return nil }
        return ToolStatus(isError: false,
                          text: "\(request.method) · 请求头 \(request.headers.count) · 参数 \(request.params.count)")
    }
}
