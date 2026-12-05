import AppKit
import JSONCore

/// 持有编辑视图，连接它和 `JSONModel`。视图随控制器存活，切换工具不丢撤销记录和滚动位置。
@MainActor final class EditorController: NSObject, NSTextViewDelegate {
    let model: JSONModel
    let scrollView: NSScrollView
    let textView: CodeTextView
    let undoManager = UndoManager()
    /// 每行开头的 UTF-16 偏移。
    private(set) var lineStarts = [0]
    private var tokens: [JSONToken] = []
    private var errorOffset: Int?
    private(set) var refreshTask: Task<Void, Never>?
    private(set) var folding: FoldingController!
    private var ruler: LineNumberRuler!

    init(model: JSONModel) {
        self.model = model
        scrollView = CodeTextView.scrollableTextView()
        textView = scrollView.documentView as! CodeTextView
        super.init()
        textView.configure()
        folding = FoldingController(editor: self)
        textView.textContentStorage?.delegate = folding
        textView.folding = folding
        textView.lineStart = { [weak self] line in
            guard let starts = self?.lineStarts, starts.indices.contains(line - 1) else { return nil }
            return starts[line - 1]
        }
        textView.delegate = self
        textView.onPaste = { [weak self] in _ = self?.paste($0) }
        scrollView.drawsBackground = false
        // 最后几行要能滚到悬浮操作条上方
        scrollView.automaticallyAdjustsContentInsets = false
        scrollView.contentInsets = NSEdgeInsets(top: 0, left: 0, bottom: 64, right: 0)
        ruler = LineNumberRuler(scrollView: scrollView, editor: self)
        scrollView.verticalRulerView = ruler
        scrollView.hasVerticalRuler = true
        scrollView.rulersVisible = true
        scrollView.contentView.postsBoundsChangedNotifications = true
        NotificationCenter.default.addObserver(self, selector: #selector(didScroll),
                                               name: NSView.boundsDidChangeNotification,
                                               object: scrollView.contentView)
        // 撤销/重做不保证触发 textDidChange
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            NotificationCenter.default.addObserver(self, selector: #selector(didUndo), name: name, object: undoManager)
        }
        textView.textStorage?.setAttributedString(
            NSAttributedString(string: model.text, attributes: CodeTextView.baseAttributes))
        updateLineStarts()
        scheduleRefresh()
    }

    func undoManager(for view: NSTextView) -> UndoManager? { undoManager }

    // MARK: - 编辑

    /// 插入原文；若是整体粘贴且内容合法，再作为单独一步撤销进行格式化。
    @discardableResult
    func paste(_ string: String) -> Task<Void, Never> {
        let auto = JSONModel.shouldAutoFormat(existing: textView.string, selection: textView.selectedRange())
        let range = auto ? NSRange(location: 0, length: textView.string.utf16.count) : textView.selectedRange()
        if auto, string.utf8.count > Self.largePaste { return pasteLarge(string) }
        replace(range, with: string)
        guard auto else { return Task {} }
        textView.setSelectedRange(NSRange(location: 0, length: 0))
        textView.scrollRangeToVisible(NSRange(location: 0, length: 0))
        return transform { JSONFormatter.format($0, indent: $1) }
    }

    private static let largePaste = 100_000

    /// 大内容不能先把原文放进视图：超长单行的排版很慢。
    /// 先在后台格式化，只显示结果，原文记在撤销记录里（⌘Z 一次回到原文）。
    private func pasteLarge(_ raw: String) -> Task<Void, Never> {
        let indent = model.indent
        textView.isEditable = false
        return Task {
            let formatted = await Task.detached(priority: .userInitiated) {
                (try? JSONParser.parse(raw)).map { JSONFormatter.format($0, indent: indent) }
            }.value
            textView.isEditable = true
            guard let formatted, formatted != raw else {
                replace(NSRange(location: 0, length: textView.string.utf16.count), with: raw)
                return
            }
            textView.breakUndoCoalescing()
            let grouped = undoManager.groupsByEvent
            if undoManager.groupingLevel == 0 { undoManager.groupsByEvent = false }
            let previous = textView.string
            // 第一步撤销记录“之前 → 原文”，第二步“原文 → 结果”
            undoManager.beginUndoGrouping()
            registerRestore(previous, redo: raw)
            undoManager.endUndoGrouping()
            undoManager.beginUndoGrouping()
            registerRestore(raw, redo: formatted)
            undoManager.endUndoGrouping()
            undoManager.groupsByEvent = grouped
            setWholeText(formatted)
            textView.setSelectedRange(NSRange(location: 0, length: 0))
        }
    }

    private func registerRestore(_ target: String, redo: String) {
        undoManager.registerUndo(withTarget: self) { editor in
            MainActor.assumeIsolated {
                editor.registerRestore(redo, redo: target)
                editor.setWholeText(target)
            }
        }
    }

    private func setWholeText(_ string: String) {
        textView.textStorage?.setAttributedString(
            NSAttributedString(string: string, attributes: CodeTextView.baseAttributes))
        sync()
    }

    /// 在后台解析并改写全文；期间内容变化则放弃。非法内容不动。
    @discardableResult
    func transform(_ convert: @escaping @Sendable (JSONNode, Int) -> String) -> Task<Void, Never> {
        let (revision, source, indent) = (model.revision, model.text, model.indent)
        return Task {
            let output = await Task.detached(priority: .userInitiated) {
                (try? JSONParser.parse(source)).map { convert($0, indent) }
            }.value
            guard let output, output != source, revision == model.revision, !textView.hasMarkedText() else { return }
            replace(NSRange(location: 0, length: source.utf16.count), with: output)
            textView.setSelectedRange(NSRange(location: 0, length: 0))
        }
    }

    private func replace(_ range: NSRange, with string: String) {
        textView.breakUndoCoalescing()
        undoManager.beginUndoGrouping()
        textView.insertText(string, replacementRange: range)
        undoManager.endUndoGrouping()
        textView.breakUndoCoalescing()
        sync()
    }

    func textDidChange(_ notification: Notification) { sync() }

    @objc private func didUndo() { sync() }

    private func sync() {
        // 输入法组字中不打扰
        guard !textView.hasMarkedText() else { return }
        // 转成原生字符串并逐字节比较：String 的 == 做 Unicode 归一化，又慢又会漏掉改动
        // 整块转码比逐字符桥接快得多
        let data = textView.textStorage?.mutableString.data(using: String.Encoding.utf8.rawValue) ?? Data()
        let current = String(decoding: data, as: UTF8.self)
        guard !current.utf8.elementsEqual(model.text.utf8) else { return }
        folding.unfoldAll()
        model.text = current
        tokens = []
        errorOffset = nil
        updateLineStarts()
        scheduleRefresh()
    }

    /// 光标跳过隐藏内容；选中了藏起来的文字（查找命中）则展开。
    func textView(_ view: NSTextView, willChangeSelectionFromCharacterRange old: NSRange,
                  toCharacterRange new: NSRange) -> NSRange {
        guard let hidden = folding.hiddenRange(containing: new.location) else { return new }
        if new.length > 0 {
            if NSMaxRange(new) <= hidden.upperBound { folding.reveal(new.location) }
            return new
        }
        let forward = new.location > old.location && hidden.upperBound < view.string.utf16.count
            && folding.hiddenRange(containing: hidden.upperBound) == nil
        return NSRange(location: forward ? hidden.upperBound : max(0, hidden.lowerBound - 1), length: 0)
    }

    // MARK: - 校验与高亮

    private func scheduleRefresh() {
        refreshTask?.cancel()
        refreshTask = Task {
            let source = model.text
            let revision = model.revision
            await model.validate()
            let root = model.root
            let (scanned, regions) = await Task.detached {
                (JSONTokenizer.tokens(in: source), root.map { JSONStructure.foldRegions(of: $0, in: source) } ?? [])
            }.value
            guard !Task.isCancelled, revision == model.revision else { return }
            tokens = scanned
            folding.regions = regions
            if case .failure(let error) = model.document { errorOffset = error.offset } else { errorOffset = nil }
            highlight()
        }
    }

    private func updateLineStarts() {
        var starts = [0]
        var offset = 0
        for byte in model.text.utf8 {
            // 按首字节累计 UTF-16 偏移：四字节字符占两个单位，续字节不占
            if byte & 0xC0 != 0x80 { offset += byte >= 0xF0 ? 2 : 1 }
            if byte == 0x0A { starts.append(offset) }
        }
        lineStarts = starts
        ruler?.updateThickness()
    }

    /// 返回包含该偏移的行号（从 1 起）。
    func line(at offset: Int) -> Int {
        var low = 0, high = lineStarts.count
        while low < high {
            let mid = (low + high) / 2
            if lineStarts[mid] <= offset { low = mid + 1 } else { high = mid }
        }
        return low
    }

    @objc private func didScroll() {
        highlight()
        ruler.needsDisplay = true
    }

    /// 只给可见区域上色。组字中返回 false。
    @discardableResult
    func highlight() -> Bool {
        guard !textView.hasMarkedText(), let storage = textView.textStorage else { return false }
        let range = visibleRange()
        storage.beginEditing()
        storage.setAttributes(CodeTextView.baseAttributes, range: range)
        var low = 0, high = tokens.count
        while low < high {
            let mid = (low + high) / 2
            if tokens[mid].range.upperBound <= range.location { low = mid + 1 } else { high = mid }
        }
        for token in tokens[low...] {
            if token.range.lowerBound >= NSMaxRange(range) { break }
            let full = NSRange(location: token.range.lowerBound, length: token.range.count)
            storage.addAttribute(.foregroundColor, value: color(token.kind),
                                 range: NSIntersectionRange(full, range))
        }
        if let errorOffset, storage.length > 0 {
            let line = (storage.string as NSString).lineRange(
                for: NSRange(location: min(errorOffset, storage.length - 1), length: 0))
            storage.addAttribute(.backgroundColor, value: NSColor.systemRed.withAlphaComponent(0.16),
                                 range: NSIntersectionRange(line, range))
        }
        storage.endEditing()
        ruler.needsDisplay = true
        return true
    }

    private func visibleRange() -> NSRange {
        let length = textView.textStorage?.length ?? 0
        let margin = 5_000, limit = 100_000
        guard length > limit,
              let manager = textView.textLayoutManager,
              let viewport = manager.textViewportLayoutController.viewportRange
        else { return NSRange(location: 0, length: min(length, limit)) }
        let origin = manager.documentRange.location
        let start = manager.offset(from: origin, to: viewport.location)
        let end = manager.offset(from: origin, to: viewport.endLocation)
        let lower = max(0, start - margin)
        let upper = min(length, min(end + margin, lower + limit))
        return NSRange(location: lower, length: max(0, upper - lower))
    }

    private func color(_ kind: JSONToken.Kind) -> NSColor {
        switch kind {
        case .key: .systemPurple
        case .string: .systemRed
        case .number: .systemBlue
        case .literal: .systemOrange
        case .punctuation: .secondaryLabelColor
        }
    }

    func jump(to offset: Int) {
        let target = NSRange(location: min(offset, textView.string.utf16.count), length: 0)
        folding.reveal(target.location)
        textView.window?.makeFirstResponder(textView)
        textView.setSelectedRange(target)
        textView.scrollRangeToVisible(target)
        highlight()
    }
}
