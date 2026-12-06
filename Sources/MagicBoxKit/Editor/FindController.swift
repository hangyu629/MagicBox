import AppKit
import Observation

/// 可以被查找条搜索的内容。范围都是 `findText` 里的 UTF-16 范围。
@MainActor protocol FindTarget: AnyObject {
    var findText: String { get }
    var findCaret: Int { get }
    /// 输入法组字中，不能改内容。
    var isComposing: Bool { get }
    func replaceMatch(_ range: NSRange, with string: String)
    func replaceDocument(with output: String)
    /// 匹配或当前项变了，重画高亮。
    func showMatches()
    func reveal(_ range: NSRange)
    /// 查找条关闭：光标停在匹配处并拿回焦点。
    func finishFinding(at range: NSRange?)
}

/// 查找与替换的状态。按字面量匹配，不区分大小写；范围均为 UTF-16。
@MainActor @Observable final class FindController {
    private static let limit = 10_000

    @ObservationIgnored private unowned let target: any FindTarget
    private(set) var isShown = false
    var showsReplace = false
    var query = "" { didSet { if query != oldValue { search(from: anchor, scroll: true) } } }
    var replacement = ""
    private(set) var matches: [NSRange] = []
    private(set) var current: Int?
    /// 每次要求聚焦输入框时加一。
    private(set) var focusRequest = 0

    init(target: any FindTarget) {
        self.target = target
    }

    /// 菜单里的查找命令。
    func perform(_ action: NSTextFinder.Action, selected: String) {
        switch action {
        case .showFindInterface: open(replace: false)
        case .showReplaceInterface: open(replace: true)
        case .nextMatch: next()
        case .previousMatch: previous()
        case .hideFindInterface: close()
        case .setSearchString: if !selected.isEmpty { query = selected }
        default: break
        }
    }

    var position: String {
        guard !query.isEmpty else { return "" }
        guard let current else { return "无结果" }
        return "\(current + 1)/\(matches.count)\(matches.count == Self.limit ? "+" : "")"
    }

    private var anchor: Int {
        current.map { matches[$0].location } ?? target.findCaret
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
        target.showMatches()
        target.finishFinding(at: last)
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
        guard let now = current, !target.isComposing else { return }
        let match = matches[now]
        target.replaceMatch(match, with: replacement)
        search(from: match.location + replacement.utf16.count, scroll: true)
    }

    func replaceAll() {
        guard !query.isEmpty, !target.isComposing else { return }
        let source = target.findText
        let output = source.replacingOccurrences(of: query, with: replacement, options: [.caseInsensitive, .literal])
        guard output != source else { return }
        target.replaceDocument(with: output)
        search(from: 0, scroll: false)
    }

    private func search(from offset: Int, scroll: Bool) {
        guard isShown else { return }
        var found: [NSRange] = []
        if !query.isEmpty {
            let text = target.findText as NSString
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
        if scroll { showCurrent() } else { target.showMatches() }
    }

    private func showCurrent() {
        if let current { target.reveal(matches[current]) }
        target.showMatches()
    }
}
