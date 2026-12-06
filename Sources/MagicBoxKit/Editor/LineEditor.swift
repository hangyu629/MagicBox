import AppKit

/// 带行号、自动换行、行高固定的纯文本编辑区。Text Diff 用段落间距插空位做对齐；SQL 工具只用编辑和上色。
@MainActor final class LineEditor: NSObject, NSTextViewDelegate {
    static let rowHeight: CGFloat = 20

    let scrollView: NSScrollView
    let textView: CodeTextView
    let undoManager = UndoManager()
    var onChange: (() -> Void)?
    private(set) var lineStarts = [0]
    /// 有差异的行。
    private(set) var tints: [Int: NSColor] = [:]
    /// 对方多出的行在本侧留的空位高度：某行上方、以及末行下方。
    private(set) var gapsBefore: [Int: CGFloat] = [:]
    private(set) var gapsAfter: [Int: CGFloat] = [:]
    /// 对方同一行换行更多时，本行下方补的高度。
    private(set) var padding: [Int: CGFloat] = [:]
    private var measured: [String: Int] = [:]
    private var measuredWidth: CGFloat = 0
    private var inlineMarks: [(NSRange, NSColor)] = []
    private var findMarks: [NSRange] = []
    private var currentMark: NSRange?
    private let overlay = DiffOverlay()
    private let leadingGap = LeadingGap()
    private var ruler: DiffRuler!

    init(text: String) {
        scrollView = CodeTextView.scrollableTextView()
        textView = scrollView.documentView as! CodeTextView
        super.init()
        textView.configure()
        textView.delegate = self
        textView.textLayoutManager?.delegate = leadingGap
        textView.onPaste = { [weak self] in
            guard let self else { return }
            textView.insertText($0, replacementRange: textView.selectedRange())
        }
        textView.typingAttributes = Self.attributes()
        scrollView.drawsBackground = false
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 84, right: 0)
        BottomFade.attach(to: scrollView)
        textView.applyPaletteSelection()
        NotificationCenter.default.addObserver(forName: Palette.didChange, object: nil, queue: .main) { [weak textView] _ in
            MainActor.assumeIsolated { textView?.applyPaletteSelection() }
        }
        textView.textStorage?.setAttributedString(NSAttributedString(string: text, attributes: Self.attributes()))
        updateLineStarts()

        overlay.pane = self
        overlay.frame = textView.bounds
        overlay.autoresizingMask = [.width, .height]
        textView.addSubview(overlay)
        ruler = DiffRuler(scrollView: scrollView, pane: self)
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true
    }

    static func attributes(before: CGFloat = 0, after: CGFloat = 0) -> [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.minimumLineHeight = rowHeight
        paragraph.maximumLineHeight = rowHeight
        paragraph.paragraphSpacingBefore = before
        paragraph.paragraphSpacing = after
        return [.font: CodeTextView.codeFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph]
    }

    /// 整块转码成原生字符串，比逐字符桥接快得多。缓存到下次改动。
    private(set) var text = ""
    private var length: Int { textView.textStorage?.length ?? 0 }

    func undoManager(for view: NSTextView) -> UndoManager? { undoManager }

    func textDidChange(_ notification: Notification) {
        updateLineStarts()
        onChange?()
    }

    /// 整篇改写，算一步撤销。
    func setText(_ string: String) {
        guard string != text else { return }
        textView.breakUndoCoalescing()
        undoManager.beginUndoGrouping()
        textView.insertText(string, replacementRange: NSRange(location: 0, length: self.length))
        undoManager.endUndoGrouping()
        textView.breakUndoCoalescing()
        updateLineStarts()
        onChange?()
    }

    private func updateLineStarts() {
        let data = textView.textStorage?.mutableString.data(using: String.Encoding.utf8.rawValue) ?? Data()
        text = String(decoding: data, as: UTF8.self)
        var starts = [0]
        var offset = 0
        for byte in text.utf8 {
            if byte & 0xC0 != 0x80 { offset += byte >= 0xF0 ? 2 : 1 }
            if byte == 0x0A { starts.append(offset) }
        }
        lineStarts = starts
        ruler?.needsDisplay = true
    }

    private func range(ofLine line: Int) -> NSRange {
        let lower = lineStarts[line]
        let upper = line + 1 < lineStarts.count ? lineStarts[line + 1] : length
        return NSRange(location: lower, length: upper - lower)
    }

    /// 按行切开，去掉行尾回车。
    nonisolated static func lines(_ text: String) -> [String] {
        text.utf8.split(separator: 0x0A, omittingEmptySubsequences: false).map {
            String(decoding: $0.last == 0x0D ? $0.dropLast() : $0, as: UTF8.self)
        }
    }

    /// 每行换行后的高度。
    func lineHeights(_ lines: [String]) -> [CGFloat] {
        guard let manager = textView.textLayoutManager, let content = manager.textContentManager,
              let container = textView.textContainer else { return [] }
        let width = container.size.width - 2 * container.lineFragmentPadding
        if width != measuredWidth {
            measuredWidth = width
            measured = [:]
        }
        let widest = CodeTextView.codeFont.pointSize * 1.3
        return lines.enumerated().map { line, text in
            // 肯定放得下的短行不必排版
            if CGFloat(text.utf16.count) * widest <= width, !text.utf8.contains(0x09) { return Self.rowHeight }
            if let rows = measured[text] { return CGFloat(rows) * Self.rowHeight }
            var rows = 1
            if lineStarts.indices.contains(line),
               let location = content.location(content.documentRange.location, offsetBy: lineStarts[line]) {
                manager.enumerateTextLayoutFragments(from: location, options: [.ensuresLayout]) { fragment in
                    rows = max(1, fragment.textLineFragments.count)
                    return false
                }
            }
            measured[text] = rows
            return CGFloat(rows) * Self.rowHeight
        }
    }

    /// 套用对比结果。组字中不打扰。
    func apply(tints: [Int: NSColor], inline: [Int: [Range<Int>]], gapsBefore: [Int: CGFloat],
               gapAtEnd: CGFloat, padding: [Int: CGFloat]) {
        guard !textView.hasMarkedText(), let storage = textView.textStorage else { return }
        var before = gapsBefore, after: [Int: CGFloat] = [:], pad = padding
        let last = lineStarts.count - 1
        if storage.length > 0 {
            if gapAtEnd > 0 { after[last] = gapAtEnd }
            // 末尾换行后的空行没有字符可挂样式，空位挂到上一行下方
            if last > 0, range(ofLine: last).length == 0 {
                let moved = (before.removeValue(forKey: last) ?? 0) + (after.removeValue(forKey: last) ?? 0)
                if moved > 0 { after[last - 1, default: 0] += moved }
                pad[last] = nil
            }
        }
        self.tints = tints
        self.gapsBefore = before
        gapsAfter = after
        self.padding = pad

        // 只改和现状不同的部分：整篇重设样式会让全文重新排版，大文件很慢
        storage.beginEditing()
        for line in lineStarts.indices {
            let target = range(ofLine: line)
            guard target.length > 0 else { continue }
            // 首段的段前间距会被系统忽略，由 LeadingGap 处理
            let spaceBefore = line == 0 ? 0 : before[line] ?? 0
            let spaceAfter = (pad[line] ?? 0) + (after[line] ?? 0)
            var effective = NSRange()
            let style = storage.attribute(.paragraphStyle, at: target.location,
                                          longestEffectiveRange: &effective, in: target) as? NSParagraphStyle
            if let style, effective.length == target.length, style.minimumLineHeight == Self.rowHeight,
               style.paragraphSpacingBefore == spaceBefore, style.paragraphSpacing == spaceAfter { continue }
            storage.setAttributes(Self.attributes(before: spaceBefore, after: spaceAfter), range: target)
        }
        inlineMarks = []
        for (line, ranges) in inline where lineStarts.indices.contains(line) {
            guard let color = tints[line] else { continue }
            for part in ranges {
                inlineMarks.append((NSRange(location: lineStarts[line] + part.lowerBound, length: part.count),
                                    color.withAlphaComponent(0.32)))
            }
        }
        paintBackgrounds(storage)
        // 首段空位变化时只需让首段重建排版片段
        let top = before[0] ?? 0
        if leadingGap.height != top, storage.length > 0 {
            leadingGap.height = top
            storage.edited(.editedAttributes, range: range(ofLine: 0), changeInLength: 0)
        }
        storage.endEditing()
        textView.textLayoutManager?.textViewportLayoutController.layoutViewport()
        textView.typingAttributes = Self.attributes()
        overlay.needsDisplay = true
        ruler.needsDisplay = true
    }

    /// 按给定范围上色，其余为正文色。spans 须按位置排序且不重叠。
    /// 只改和现状不同的部分：整篇重设会让全文重新排版。
    func colorize(_ spans: [(Range<Int>, NSColor)]) {
        guard !textView.hasMarkedText(), let storage = textView.textStorage else { return }
        storage.beginEditing()
        func paint(_ lower: Int, _ upper: Int, _ color: NSColor) {
            let range = NSRange(location: lower, length: max(0, upper - lower))
            guard range.length > 0, upper <= storage.length else { return }
            var effective = NSRange()
            let current = storage.attribute(.foregroundColor, at: lower, longestEffectiveRange: &effective,
                                            in: range) as? NSColor
            if current != color || effective.length != range.length {
                storage.addAttribute(.foregroundColor, value: color, range: range)
            }
        }
        var end = 0
        for (range, color) in spans where range.upperBound <= storage.length {
            paint(end, range.lowerBound, .labelColor)
            paint(range.lowerBound, range.upperBound, color)
            end = range.upperBound
        }
        paint(end, storage.length, .labelColor)
        storage.endEditing()
    }

    func mark(_ matches: [NSRange], current: NSRange?) {
        findMarks = matches
        currentMark = current
        guard !textView.hasMarkedText(), let storage = textView.textStorage else { return }
        storage.beginEditing()
        paintBackgrounds(storage)
        storage.endEditing()
    }

    /// 底色分两层：行内差异在下，查找匹配在上。
    private func paintBackgrounds(_ storage: NSTextStorage) {
        var stale: [NSRange] = []
        storage.enumerateAttribute(.backgroundColor, in: NSRange(location: 0, length: storage.length)) { value, range, _ in
            if value != nil { stale.append(range) }
        }
        for range in stale { storage.removeAttribute(.backgroundColor, range: range) }
        func paint(_ range: NSRange, _ color: NSColor) {
            if NSMaxRange(range) <= storage.length { storage.addAttribute(.backgroundColor, value: color, range: range) }
        }
        for (range, color) in inlineMarks { paint(range, color) }
        for range in findMarks {
            paint(range, range == currentMark
                ? .systemOrange.withAlphaComponent(0.6) : .systemYellow.withAlphaComponent(0.28))
        }
    }

    /// 把匹配处滚到视口中部。
    func scrollToCenter(_ range: NSRange) {
        var low = 0, high = lineStarts.count
        while low < high {
            let mid = (low + high) / 2
            if lineStarts[mid] <= range.location { low = mid + 1 } else { high = mid }
        }
        textView.scrollRangeToVisible(range)
        let clip = scrollView.contentView
        let limit = max(0, textView.frame.height + scrollView.contentInsets.bottom - clip.bounds.height)
        let y = lineTop(low - 1) + textView.textContainerOrigin.y - clip.bounds.height / 2
        // 横向位置保持原值：有行号栏时它是负的，设成 0 会盖住行号
        clip.scroll(to: NSPoint(x: clip.bounds.minX, y: min(max(0, y), limit)))
        scrollView.reflectScrolledClipView(clip)
        // 长行换行后匹配可能不在首个视觉行
        textView.scrollRangeToVisible(range)
    }

    /// 某行文字顶部在文本容器里的纵坐标。
    func lineTop(_ line: Int) -> CGFloat {
        guard lineStarts.indices.contains(line), let manager = textView.textLayoutManager,
              let content = manager.textContentManager,
              let location = content.location(content.documentRange.location, offsetBy: lineStarts[line])
        else { return 0 }
        manager.ensureLayout(for: NSTextRange(location: content.documentRange.location, end: location) ?? manager.documentRange)
        var top: CGFloat = 0
        manager.enumerateTextLayoutFragments(from: location, options: [.ensuresLayout, .ensuresExtraLineFragment]) { fragment in
            let isTrailingEmpty = lineStarts[line] == length && line > 0
            let part = isTrailingEmpty ? fragment.textLineFragments.last : fragment.textLineFragments.first
            top = fragment.layoutFragmentFrame.minY + (part?.typographicBounds.minY ?? 0)
            return false
        }
        return top
    }

    /// 视口内的行号及其顶部纵坐标（文本视图坐标）。
    func visibleLines() -> [(line: Int, y: CGFloat, height: CGFloat)] {
        guard let manager = textView.textLayoutManager, let content = manager.textContentManager else { return [] }
        let visible = textView.visibleRect
        let inset = textView.textContainerOrigin.y
        let start = manager.textLayoutFragment(for: CGPoint(x: 0, y: max(0, visible.minY - inset)))?
            .rangeInElement.location ?? content.documentRange.location
        var out: [(Int, CGFloat, CGFloat)] = []
        manager.enumerateTextLayoutFragments(from: start, options: [.ensuresLayout]) { fragment in
            let frame = fragment.layoutFragmentFrame
            if frame.minY + inset > visible.maxY { return false }
            let offset = content.offset(from: content.documentRange.location, to: fragment.rangeInElement.location)
            var low = 0, high = lineStarts.count
            while low < high {
                let mid = (low + high) / 2
                if lineStarts[mid] <= offset { low = mid + 1 } else { high = mid }
            }
            let height = CGFloat(max(1, fragment.textLineFragments.count)) * Self.rowHeight
            out.append((low - 1, frame.minY + inset + (fragment.textLineFragments.first?.typographicBounds.minY ?? 0), height))
            return true
        }
        return out
    }

    func redraw() {
        overlay.needsDisplay = true
        ruler.needsDisplay = true
    }
}

/// 首段上方的空位：段落样式在首段无效，换成自带上边距的排版片段。
private final class LeadingGap: NSObject, NSTextLayoutManagerDelegate {
    var height: CGFloat = 0

    func textLayoutManager(_ manager: NSTextLayoutManager, textLayoutFragmentFor location: any NSTextLocation,
                           in element: NSTextElement) -> NSTextLayoutFragment {
        // 不能用 offset(from:to:)：它从头数起，逐片段调用会变成平方复杂度
        guard height > 0, location.compare(manager.documentRange.location) == .orderedSame else {
            return NSTextLayoutFragment(textElement: element, range: element.elementRange)
        }
        let fragment = PaddedFragment(textElement: element, range: element.elementRange)
        fragment.gap = height
        return fragment
    }
}

private final class PaddedFragment: NSTextLayoutFragment {
    var gap: CGFloat = 0
    override var topMargin: CGFloat { gap }
}

/// 整行底色和对方多出行的空位。盖在文字上方，所以颜色要淡。
private final class DiffOverlay: NSView {
    weak var pane: LineEditor?
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let pane else { return }
        func fill(_ color: NSColor, _ y: CGFloat, _ height: CGFloat) {
            color.setFill()
            NSRect(x: 0, y: y, width: bounds.width, height: height).fill(using: .sourceOver)
        }
        let gap = NSColor.labelColor.withAlphaComponent(0.05)
        for (line, y, height) in pane.visibleLines() {
            let block = height + (pane.padding[line] ?? 0)
            if let tint = pane.tints[line] { fill(tint.withAlphaComponent(0.13), y, block) }
            if let space = pane.gapsBefore[line] { fill(gap, y - space, space) }
            if let space = pane.gapsAfter[line] { fill(gap, y + block, space) }
        }
    }
}

private final class DiffRuler: NSRulerView {
    private weak var pane: LineEditor?

    init(scrollView: NSScrollView, pane: LineEditor) {
        self.pane = pane
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clientView = scrollView.documentView
        clipsToBounds = true
        ruleThickness = 44
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError() }

    override func draw(_ dirtyRect: NSRect) {
        guard let pane else { return }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
            .foregroundColor: NSColor.tertiaryLabelColor,
        ]
        for (line, y, _) in pane.visibleLines() {
            let label = String(line + 1) as NSString
            let size = label.size(withAttributes: attributes)
            let top = convert(NSPoint(x: 0, y: y), from: pane.textView).y
            label.draw(at: NSPoint(x: ruleThickness - size.width - 8, y: top + LineEditor.rowHeight - size.height - 1), // 与正文基线对齐
                       withAttributes: attributes)
        }
    }
}
