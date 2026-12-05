import AppKit
import JSONCore

/// 记录哪些区域被折叠。只影响显示，不改文本。
@MainActor final class FoldingController: NSObject, @preconcurrency NSTextContentStorageDelegate {
    private unowned let editor: EditorController
    private var byLine: [Int: FoldRegion] = [:] { didSet { updateHidden() } }
    private(set) var folded: Set<Int> = [] { didSet { updateHidden() } }
    /// 合并后的隐藏行段，按行号排序；按层折叠时折叠点很多，不能逐个遍历。
    private var hidden: [ClosedRange<Int>] = []

    init(editor: EditorController) {
        self.editor = editor
    }

    var regions: [FoldRegion] {
        get { byLine.values.sorted { $0.openLine < $1.openLine } }
        set {
            // 闭合行若还带着别的内容，折叠会把它一起藏掉，这种区域不提供折叠
            var next: [Int: FoldRegion] = [:]
            for region in newValue where next[region.openLine] == nil && isStandaloneClose(region) {
                next[region.openLine] = region
            }
            byLine = next
            folded.formIntersection(byLine.keys)
        }
    }

    func isFoldable(line: Int) -> Bool { byLine[line] != nil }

    func toggle(openLine: Int) {
        guard byLine[openLine] != nil else { return }
        if folded.remove(openLine) == nil { folded.insert(openLine) }
        relayout()
    }

    func unfoldAll() {
        let had = !folded.isEmpty
        folded = []
        byLine = [:]
        if had { relayout() }
    }

    /// 保留前 level 层展开，更深的全部收起。最外层容器是第 0 层的开口，它的直接内容算第 1 层。
    func fold(toLevel level: Int?) {
        var next: Set<Int> = []
        if let level {
            var open: [Int] = [] // 外层区域的结束行
            for region in regions {
                while let end = open.last, region.openLine > end { open.removeLast() }
                if open.count >= level { next.insert(region.openLine) }
                open.append(region.closeLine)
            }
        }
        guard next != folded else { return }
        folded = next
        relayout()
    }

    /// 从 range 里去掉被收起的部分。
    func visibleSegments(of range: NSRange) -> [NSRange] {
        let starts = editor.lineStarts
        var out: [NSRange] = []
        var from = range.location
        let end = NSMaxRange(range)
        for lines in hidden {
            let lower = lines.lowerBound <= starts.count ? starts[lines.lowerBound - 1] : end
            let upper = lines.upperBound < starts.count ? starts[lines.upperBound] : end
            if upper <= from { continue }
            if lower >= end { break }
            if lower > from { out.append(NSRange(location: from, length: lower - from)) }
            from = upper
        }
        if from < end { out.append(NSRange(location: from, length: end - from)) }
        return out
    }

    private func updateHidden() {
        var out: [ClosedRange<Int>] = []
        for open in folded.sorted() {
            guard let region = byLine[open], region.closeLine > region.openLine else { continue }
            let range = (region.openLine + 1)...region.closeLine
            if let last = out.last, range.lowerBound <= last.upperBound + 1 {
                out[out.count - 1] = last.lowerBound...max(last.upperBound, range.upperBound)
            } else {
                out.append(range)
            }
        }
        hidden = out
    }

    func isHidden(line: Int) -> Bool {
        var low = 0, high = hidden.count
        while low < high {
            let mid = (low + high) / 2
            if hidden[mid].upperBound < line { low = mid + 1 } else { high = mid }
        }
        return low < hidden.count && hidden[low].contains(line)
    }

    func placeholder(forOpenLine line: Int) -> String? {
        guard folded.contains(line), let region = byLine[line] else { return nil }
        let comma = text(ofLine: region.closeLine).hasSuffix(",") ? "," : ""
        return "… \(region.count) 项 \(region.isObject ? "}" : "]")\(comma)"
    }

    /// 偏移落在某段隐藏内容里时，返回那段隐藏范围。
    func hiddenRange(containing offset: Int) -> Range<Int>? {
        var result: Range<Int>?
        for open in folded {
            guard let region = byLine[open] else { continue }
            let range = characterRange(of: region)
            let atEnd = offset == range.upperBound && range.upperBound == editor.textView.string.utf16.count
            if range.contains(offset) || atEnd, range.count > (result?.count ?? 0) { result = range }
        }
        return result
    }

    /// 展开所有盖住该偏移的区域。
    func reveal(_ offset: Int) {
        let line = editor.line(at: offset)
        let covering = folded.filter { open in
            guard let region = byLine[open] else { return false }
            return line > region.openLine && line <= region.closeLine
        }
        guard !covering.isEmpty else { return }
        folded.subtract(covering)
        relayout()
    }

    private func characterRange(of region: FoldRegion) -> Range<Int> {
        let starts = editor.lineStarts
        let length = editor.textView.string.utf16.count
        let lower = region.openLine < starts.count ? starts[region.openLine] : length
        let upper = region.closeLine < starts.count ? starts[region.closeLine] : length
        return lower..<max(lower, upper)
    }

    private func text(ofLine line: Int) -> String {
        let starts = editor.lineStarts
        guard line >= 1, line <= starts.count else { return "" }
        let string = editor.textView.string as NSString
        let lower = starts[line - 1]
        let upper = line < starts.count ? starts[line] : string.length
        return string.substring(with: NSRange(location: lower, length: upper - lower))
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private func isStandaloneClose(_ region: FoldRegion) -> Bool {
        let close = region.isObject ? "}" : "]"
        let line = text(ofLine: region.closeLine)
        return line == close || line == close + ","
    }

    private func relayout() {
        let view = editor.textView
        guard let storage = view.textContentStorage, let manager = view.textLayoutManager,
              let textStorage = storage.textStorage else { return }
        storage.performEditingTransaction {
            textStorage.edited(.editedAttributes, range: NSRange(location: 0, length: textStorage.length),
                               changeInLength: 0)
        }
        manager.invalidateLayout(for: manager.documentRange)
        manager.textViewportLayoutController.layoutViewport()
        editor.highlight()
        view.placeholders.needsDisplay = true
        view.enclosingScrollView?.verticalRulerView?.needsDisplay = true
    }

    func textContentManager(_ manager: NSTextContentManager, shouldEnumerate element: NSTextElement,
                            options: NSTextContentManager.EnumerationOptions) -> Bool {
        guard !folded.isEmpty, let start = element.elementRange?.location else { return true }
        return !isHidden(line: editor.line(at: manager.offset(from: manager.documentRange.location, to: start)))
    }
}
