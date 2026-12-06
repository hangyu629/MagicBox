import AppKit
import JSONCore
import SwiftUI

/// JSON 工具里的“字段提取与汇总”面板。
@MainActor @Observable final class ExtractModel {
    enum CopyKind { case values, json, counts }

    private(set) var isShown = false
    var query = "" { didSet { if query != oldValue { refresh() } } }
    var caseSensitive = false { didSet { refresh() } }
    var flatten = true { didSet { refresh() } }
    private(set) var summary: FieldSummary?
    private(set) var busy = false
    /// 每按一次加一，让输入框重新取得焦点。
    private(set) var focusRequest = 0
    private(set) var task: Task<Void, Never>?
    @ObservationIgnored private var cursor: [String: Int] = [:]
    @ObservationIgnored private unowned let model: JSONModel
    @ObservationIgnored private let select: (NSRange) -> Void

    init(model: JSONModel, select: @escaping (NSRange) -> Void) {
        self.model = model
        self.select = select
    }

    /// `prefill` 是编辑区里选中的文字，像字段名就填进来。
    func open(prefill: String?) {
        isShown = true
        focusRequest += 1
        if let word = prefill?.trimmingCharacters(in: .whitespacesAndNewlines), !word.isEmpty, word.count <= 64,
           !word.contains(where: \.isNewline) {
            query = word
        }
        refresh()
    }

    func close() { isShown = false }

    func refresh() {
        task?.cancel()
        cursor = [:]
        guard isShown, !query.trimmingCharacters(in: .whitespaces).isEmpty, let root = model.root else {
            summary = nil
            busy = false
            return
        }
        busy = true
        let (query, caseSensitive, flatten, revision) = (query, caseSensitive, flatten, model.revision)
        task = Task {
            let result = await Task.detached(priority: .userInitiated) {
                FieldExtractor.summary(of: FieldExtractor.matches(in: root, query: query, caseSensitive: caseSensitive),
                                       flatten: flatten)
            }.value
            guard !Task.isCancelled, revision == model.revision else { return }
            summary = result
            busy = false
        }
    }

    /// 一行摘要；没有查询时为空。
    var line: String {
        let name = query.trimmingCharacters(in: .whitespaces)
        guard !name.isEmpty, let summary else { return busy ? "统计中…" : "" }
        if summary.matchCount == 0 { return "没有找到 \(name)" }
        let values = summary.entries.reduce(0) { $0 + $1.count }
        return "\(name) 出现 \(summary.matchCount) 处，\(values) 个值，去重后 \(summary.entries.count) 种"
    }

    /// 跳到这个值出现的位置；再点一次跳到下一处。
    func jump(to entry: FieldSummary.Entry) {
        guard !entry.locations.isEmpty else { return }
        let next = cursor[entry.id, default: -1] + 1
        let index = next % entry.locations.count
        cursor[entry.id] = index
        let range = entry.locations[index]
        select(NSRange(location: range.lowerBound, length: range.count))
    }

    func position(of entry: FieldSummary.Entry) -> Int? { cursor[entry.id].map { $0 + 1 } }

    func copyText(_ kind: CopyKind) -> String {
        let entries = summary?.entries ?? []
        switch kind {
        case .values:
            return entries.map(\.text).joined(separator: "\n")
        case .counts:
            return entries.map { "\($0.count)\t\($0.text)" }.joined(separator: "\n")
        case .json:
            let items = entries.map { entry in
                switch entry.kind {
                case .string: Convert.quote(entry.text)
                default: entry.text
                }
            }
            let raw = "[" + items.joined(separator: ",") + "]"
            return (try? JSONParser.parse(raw)).map { JSONFormatter.format($0, indent: 2) } ?? raw
        }
    }
}
