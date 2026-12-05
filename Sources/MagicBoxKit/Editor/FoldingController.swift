import AppKit
import JSONCore

/// 记录哪些区域被折叠。只影响显示，不改文本。
@MainActor final class FoldingController: NSObject, @preconcurrency NSTextContentStorageDelegate {
    private unowned let editor: EditorController
    private var byLine: [Int: FoldRegion] = [:]
    private(set) var folded: Set<Int> = []

    init(editor: EditorController) {
        self.editor = editor
    }

    var regions: [FoldRegion] {
        get { byLine.values.sorted { $0.openLine < $1.openLine } }
        set {
            // 闭合行若还带着别的内容，折叠会把它一起藏掉，这种区域不提供折叠
            byLine = [:]
            for region in newValue where isStandaloneClose(region) && byLine[region.openLine] == nil {
                byLine[region.openLine] = region
            }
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

    func isHidden(line: Int) -> Bool {
        folded.contains { open in
            guard let region = byLine[open] else { return false }
            return line > region.openLine && line <= region.closeLine
        }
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
        view.placeholders.needsDisplay = true
        view.enclosingScrollView?.verticalRulerView?.needsDisplay = true
    }

    func textContentManager(_ manager: NSTextContentManager, shouldEnumerate element: NSTextElement,
                            options: NSTextContentManager.EnumerationOptions) -> Bool {
        guard !folded.isEmpty, let start = element.elementRange?.location else { return true }
        return !isHidden(line: editor.line(at: manager.offset(from: manager.documentRange.location, to: start)))
    }
}
