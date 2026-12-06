import AppKit

@MainActor final class SQLEditorController {
    let model: SQLModel
    let pane: LineEditor
    private(set) var find: FindController!

    init(model: SQLModel) {
        self.model = model
        pane = LineEditor(text: model.text)
        find = FindController(target: self)
        pane.onChange = { [weak self] in self?.textChanged() }
        pane.textView.onPaste = { [weak self] in self?.paste($0) }
        pane.textView.onFind = { [weak self] action in
            guard let self else { return }
            find.perform(action, selected: (pane.text as NSString).substring(with: pane.textView.selectedRange()))
        }
        for name in [Notification.Name.NSUndoManagerDidUndoChange, .NSUndoManagerDidRedoChange] {
            NotificationCenter.default.addObserver(forName: name, object: pane.undoManager, queue: nil) { [weak self] _ in
                MainActor.assumeIsolated { self?.pane.textDidChange(Notification(name: NSText.didChangeNotification)) }
            }
        }
        NotificationCenter.default.addObserver(forName: Palette.didChange, object: nil, queue: .main) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.pane.textView.applyPaletteSelection()
                self?.colorize()
            }
        }
        pane.textView.applyPaletteSelection()
        colorize()
    }

    private var recolor: Task<Void, Never>?

    private func textChanged() {
        guard !pane.textView.hasMarkedText() else { return }
        model.text = pane.text
        recolor?.cancel()
        if model.byteCount <= SQLModel.immediateLimit {
            colorize()
        } else {
            recolor = Task { [weak self] in
                try? await Task.sleep(for: .milliseconds(150))
                if !Task.isCancelled { self?.colorize() }
            }
        }
        find.textChanged()
    }

    /// 插入原文；整体粘贴时再作为单独一步撤销进行格式化。
    func paste(_ string: String) {
        let auto = JSONModel.shouldAutoFormat(existing: pane.text, selection: pane.textView.selectedRange())
        guard auto else {
            pane.textView.insertText(string, replacementRange: pane.textView.selectedRange())
            return
        }
        pane.setText(string)
        format()
        pane.textView.setSelectedRange(NSRange(location: 0, length: 0))
    }

    func format() {
        rewrite { try SQLFormatter.format($0, indent: model.indent, uppercase: model.uppercase) }
    }

    func minify() {
        rewrite { try SQLFormatter.minify($0, uppercase: model.uppercase) }
    }

    /// 开关切换后立即改现有内容，可撤销。
    func applyCase() {
        let selection = pane.textView.selectedRange()
        rewrite { try SQLFormatter.recase($0, uppercase: model.uppercase) }
        pane.textView.setSelectedRange(selection)
    }

    private func rewrite(_ convert: (String) throws -> String) {
        guard !pane.textView.hasMarkedText(), let output = try? convert(pane.text) else { return }
        Motion.crossfade(pane.scrollView, bytes: output.utf8.count)
        pane.setText(output)
    }

    private func colorize() {
        let tokens = (try? SQLTokenizer.tokens(in: pane.text)) ?? []
        let palette = Palette.current
        pane.colorize(tokens.compactMap { token in
            let color: NSColor? = switch token.kind {
            // END 不是保留字，但和 CASE 成对，一起上色
            case .word: SQLFormatter.reserved.contains(token.upper) || token.upper == "END" ? palette.color(.key) : nil
            case .string: palette.color(.string)
            case .number: palette.color(.number)
            case .comment: palette.color(.punctuation)
            default: nil
            }
            return color.map { (token.range, $0) }
        })
    }

    func jump(to offset: Int) {
        let target = NSRange(location: min(offset, pane.text.utf16.count), length: 0)
        pane.textView.window?.makeFirstResponder(pane.textView)
        pane.textView.setSelectedRange(target)
        pane.scrollToCenter(target)
    }
}

extension SQLEditorController: FindTarget {
    var findText: String { pane.text }
    var findCaret: Int { pane.textView.selectedRange().location }
    var isComposing: Bool { pane.textView.hasMarkedText() }

    func replaceMatch(_ range: NSRange, with string: String) {
        pane.setText((pane.text as NSString).replacingCharacters(in: range, with: string))
    }

    func replaceDocument(with output: String) { pane.setText(output) }
    func showMatches() { pane.mark(find.matches, current: find.current.map { find.matches[$0] }) }
    func reveal(_ range: NSRange) { pane.scrollToCenter(range) }

    func finishFinding(at range: NSRange?) {
        if let range { pane.textView.setSelectedRange(range) }
        pane.textView.window?.makeFirstResponder(pane.textView)
    }
}
