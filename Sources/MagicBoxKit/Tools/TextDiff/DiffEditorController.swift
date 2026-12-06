import AppKit

/// 连接两侧编辑区和模型：重新对比、同步滚动、在差异间跳转。
@MainActor final class DiffEditorController: NSObject {
    let model: DiffModel
    let left: LineEditor
    let right: LineEditor
    let view: NSStackView
    private(set) var current: Int?
    private(set) var find: FindController!
    private var task: Task<Void, Never>?
    private var syncing = false
    private var alignedWidth: CGFloat = 0

    init(model: DiffModel) {
        self.model = model
        left = LineEditor(text: model.left)
        right = LineEditor(text: model.right)
        let divider = NSBox()
        divider.boxType = .separator
        view = NSStackView(views: [left.scrollView, divider, right.scrollView])
        super.init()
        find = FindController(target: self)
        view.spacing = 0
        view.distribution = .fill
        view.alignment = .height
        left.scrollView.widthAnchor.constraint(equalTo: right.scrollView.widthAnchor).isActive = true
        for pane in [left, right] {
            pane.onChange = { [weak self] in self?.textChanged() }
            pane.textView.onFind = { [weak self, weak pane] action in
                guard let self, let pane else { return }
                find.perform(action, selected: (pane.text as NSString).substring(with: pane.textView.selectedRange()))
            }
            pane.scrollView.contentView.postsBoundsChangedNotifications = true
            pane.scrollView.contentView.postsFrameChangedNotifications = true
            NotificationCenter.default.addObserver(self, selector: #selector(didResize),
                                                   name: NSView.frameDidChangeNotification,
                                                   object: pane.scrollView.contentView)
            NotificationCenter.default.addObserver(self, selector: #selector(didScroll),
                                                   name: NSView.boundsDidChangeNotification,
                                                   object: pane.scrollView.contentView)
            for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
                NotificationCenter.default.addObserver(self, selector: #selector(didUndo),
                                                       name: name, object: pane.undoManager)
            }
        }
        refresh()
    }

    private func textChanged() {
        model.left = left.text
        model.right = right.text
        find.textChanged()
        refresh(delay: .milliseconds(120))
    }

    @objc private func didUndo() {
        for pane in [left, right] { pane.textDidChange(Notification(name: NSText.didChangeNotification)) }
    }

    @discardableResult
    func refresh(delay: Duration = .zero) -> Task<Void, Never> {
        task?.cancel()
        let next = Task {
            if delay > .zero { try? await Task.sleep(for: delay) }
            guard !Task.isCancelled else { return }
            let (a, b, ignore) = (model.left, model.right, model.ignoreWhitespace)
            let (result, inline, leftLines, rightLines) = await Task.detached(priority: .userInitiated) {
                let result = DiffEngine.compare(a, b, ignoreWhitespace: ignore)
                var inline: (left: [Int: [Range<Int>]], right: [Int: [Range<Int>]]) = ([:], [:])
                // 差异极多时只标整行
                let leftLines = LineEditor.lines(a), rightLines = LineEditor.lines(b)
                if result.changed <= 2_000 {
                    for row in result.rows where row.kind == .changed {
                        let parts = DiffEngine.inline(leftLines[row.left!], rightLines[row.right!])
                        inline.left[row.left!] = parts.left
                        inline.right[row.right!] = parts.right
                    }
                }
                return (result, inline, leftLines, rightLines)
            }.value
            guard !Task.isCancelled else { return }
            model.result = result
            current = nil
            align(result.rows, inline: inline, leftHeights: left.lineHeights(leftLines),
                  rightHeights: right.lineHeights(rightLines))
        }
        task = next
        return next
    }

    /// 每个对比行取两侧较高者；缺行的一侧留同样高的空位。
    private func align(_ rows: [DiffRow], inline: (left: [Int: [Range<Int>]], right: [Int: [Range<Int>]]),
                       leftHeights: [CGFloat], rightHeights: [CGFloat]) {
        struct Side {
            var tints: [Int: NSColor] = [:]
            var gaps: [Int: CGFloat] = [:], padding: [Int: CGFloat] = [:]
            var pending: CGFloat = 0

            mutating func add(_ line: Int?, own: CGFloat, other: CGFloat, tint: NSColor?) {
                guard let line else {
                    pending += other
                    return
                }
                if pending > 0 { gaps[line] = pending }
                pending = 0
                if other > own { padding[line] = other - own }
                tints[line] = tint
            }
        }
        func height(_ heights: [CGFloat], _ line: Int?) -> CGFloat {
            guard let line else { return 0 }
            return heights.indices.contains(line) ? heights[line] : LineEditor.rowHeight
        }
        var a = Side(), b = Side()
        for row in rows {
            let l = height(leftHeights, row.left), r = height(rightHeights, row.right)
            let different = row.kind != .same
            a.add(row.left, own: l, other: r, tint: different ? .systemRed : nil)
            b.add(row.right, own: r, other: l, tint: different ? .systemGreen : nil)
        }
        left.apply(tints: a.tints, inline: inline.left, gapsBefore: a.gaps, gapAtEnd: a.pending, padding: a.padding)
        right.apply(tints: b.tints, inline: inline.right, gapsBefore: b.gaps, gapAtEnd: b.pending, padding: b.padding)
    }

    /// 宽度变了，换行位置跟着变，需要重新对齐。
    @objc private func didResize() {
        let width = left.scrollView.contentView.bounds.width
        guard width != alignedWidth else { return }
        alignedWidth = width
        refresh(delay: .milliseconds(60))
    }

    @objc private func didScroll(_ notification: Notification) {
        guard !syncing, let source = notification.object as? NSClipView else { return }
        let target = source === left.scrollView.contentView ? right : left
        syncing = true
        target.scrollView.contentView.scroll(to: source.bounds.origin)
        target.scrollView.reflectScrolledClipView(target.scrollView.contentView)
        syncing = false
        left.redraw()
        right.redraw()
    }

    func move(_ delta: Int) {
        let hunks = model.result.hunks
        guard !hunks.isEmpty else { return }
        let next = current.map { ($0 + delta + hunks.count) % hunks.count } ?? (delta > 0 ? 0 : hunks.count - 1)
        current = next
        let row = model.result.rows[hunks[next].lowerBound]
        let (pane, line) = row.left.map { (left, $0) } ?? (right, row.right ?? 0)
        let clip = pane.scrollView.contentView
        let y = pane.lineTop(line) - clip.bounds.height / 3
        clip.scroll(to: NSPoint(x: clip.bounds.minX, y: max(0, y)))
        pane.scrollView.reflectScrolledClipView(clip)
    }

    func swap() {
        let (a, b) = (left.text, right.text)
        left.setText(b)
        right.setText(a)
    }

    func clear() {
        left.setText("")
        right.setText("")
    }

    func toggleWhitespace() {
        model.ignoreWhitespace.toggle()
        refresh()
    }
}

/// 两侧当成一篇来搜：左侧在前，中间用 NUL 隔开，匹配不会跨侧。
extension DiffEditorController: FindTarget {
    private static let separator = "\0"
    private var rightStart: Int { left.text.utf16.count + 1 }

    private func locate(_ range: NSRange) -> (LineEditor, NSRange) {
        range.location < rightStart
            ? (left, range)
            : (right, NSRange(location: range.location - rightStart, length: range.length))
    }

    var findText: String { left.text + Self.separator + right.text }

    var findCaret: Int {
        let focused = right.textView.window?.firstResponder === right.textView
        return focused ? rightStart + right.textView.selectedRange().location : left.textView.selectedRange().location
    }

    var isComposing: Bool { left.textView.hasMarkedText() || right.textView.hasMarkedText() }

    func replaceMatch(_ range: NSRange, with string: String) {
        let (pane, local) = locate(range)
        pane.setText((pane.text as NSString).replacingCharacters(in: local, with: string))
    }

    /// 两侧各记一步撤销。
    func replaceDocument(with output: String) {
        let parts = output.components(separatedBy: Self.separator)
        guard parts.count == 2 else { return }
        left.setText(parts[0])
        right.setText(parts[1])
    }

    func showMatches() {
        var marks: (left: [NSRange], right: [NSRange]) = ([], [])
        for match in find.matches {
            let (pane, local) = locate(match)
            if pane === left { marks.left.append(local) } else { marks.right.append(local) }
        }
        let now = find.current.map { locate(find.matches[$0]) }
        left.mark(marks.left, current: now?.0 === left ? now?.1 : nil)
        right.mark(marks.right, current: now?.0 === right ? now?.1 : nil)
    }

    func reveal(_ range: NSRange) {
        let (pane, local) = locate(range)
        pane.scrollToCenter(local)
    }

    func finishFinding(at range: NSRange?) {
        let (pane, local) = range.map(locate) ?? (left, left.textView.selectedRange())
        pane.textView.setSelectedRange(local)
        pane.textView.window?.makeFirstResponder(pane.textView)
    }
}
