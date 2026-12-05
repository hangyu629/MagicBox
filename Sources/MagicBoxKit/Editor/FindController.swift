import AppKit
import Observation

/// 查找与替换的状态。按字面量匹配，不区分大小写；范围均为 UTF-16。
@MainActor @Observable final class FindController {
    private static let limit = 10_000

    @ObservationIgnored private unowned let editor: EditorController
    private(set) var isShown = false
    var showsReplace = false
    var query = "" { didSet { if query != oldValue { search(from: anchor, scroll: true) } } }
    var replacement = ""
    private(set) var matches: [NSRange] = []
    private(set) var current: Int?
    /// 每次要求聚焦输入框时加一。
    private(set) var focusRequest = 0

    init(editor: EditorController) {
        self.editor = editor
    }

    var position: String {
        guard !query.isEmpty else { return "" }
        guard let current else { return "无结果" }
        return "\(current + 1)/\(matches.count)\(matches.count == Self.limit ? "+" : "")"
    }

    private var anchor: Int {
        current.map { matches[$0].location } ?? editor.textView.selectedRange().location
    }

    func open(replace: Bool) {
        isShown = true
        showsReplace = replace || showsReplace
        focusRequest += 1
        search(from: anchor, scroll: !query.isEmpty)
    }

    /// 关闭后光标停在当前匹配处。
    func close() {
        let last = current.map { matches[$0] }
        isShown = false
        showsReplace = false
        matches = []
        current = nil
        editor.highlight()
        if let last { editor.textView.setSelectedRange(last) }
        editor.textView.window?.makeFirstResponder(editor.textView)
    }

    func next() { move(1) }
    func previous() { move(-1) }

    private func move(_ delta: Int) {
        guard let now = current else { return }
        current = (now + delta + matches.count) % matches.count
        showCurrent()
    }

    /// 文本变化后重新匹配。
    func textChanged() {
        if isShown { search(from: anchor, scroll: false) }
    }

    func replaceCurrent() {
        guard let now = current, !editor.textView.hasMarkedText() else { return }
        let target = matches[now]
        editor.replace(target, with: replacement)
        search(from: target.location + replacement.utf16.count, scroll: true)
    }

    func replaceAll() {
        guard !query.isEmpty, !editor.textView.hasMarkedText() else { return }
        let source = editor.model.text
        let output = source.replacingOccurrences(of: query, with: replacement, options: [.caseInsensitive, .literal])
        guard output != source else { return }
        editor.replaceAll(with: output)
        search(from: 0, scroll: false)
    }

    private func search(from offset: Int, scroll: Bool) {
        guard isShown else { return }
        var found: [NSRange] = []
        if !query.isEmpty {
            let text = editor.textView.string as NSString
            var rest = NSRange(location: 0, length: text.length)
            while found.count < Self.limit {
                let hit = text.range(of: query, options: [.caseInsensitive, .literal], range: rest)
                guard hit.location != NSNotFound, hit.length > 0 else { break }
                found.append(hit)
                rest = NSRange(location: NSMaxRange(hit), length: text.length - NSMaxRange(hit))
            }
        }
        matches = found
        current = found.isEmpty ? nil : found.firstIndex { $0.location >= offset } ?? 0
        if scroll { showCurrent() } else { editor.highlight() }
    }

    private func showCurrent() {
        if let current { editor.scrollToCenter(matches[current]) }
        editor.highlight()
    }
}
