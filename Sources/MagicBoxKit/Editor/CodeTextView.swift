import AppKit

/// 纯文本代码编辑视图（TextKit 2），关闭一切会改动用户字符的系统特性。
final class CodeTextView: NSTextView {
    var onPaste: ((String) -> Void)?
    var onFind: ((NSTextFinder.Action) -> Void)?
    weak var folding: FoldingController?
    var lineStart: ((Int) -> Int?)? {
        didSet {
            placeholders.owner = self
            placeholders.frame = bounds
            placeholders.autoresizingMask = [.width, .height]
            addSubview(placeholders)
        }
    }
    let placeholders = FoldPlaceholderView()

    static let codeFont = NSFont.monospacedSystemFont(ofSize: 13, weight: .regular)

    static var baseAttributes: [NSAttributedString.Key: Any] {
        let paragraph = NSMutableParagraphStyle()
        paragraph.lineHeightMultiple = 1.25
        return [.font: codeFont, .foregroundColor: NSColor.labelColor, .paragraphStyle: paragraph]
    }

    func configure() {
        isRichText = false
        allowsUndo = true
        isAutomaticQuoteSubstitutionEnabled = false
        isAutomaticDashSubstitutionEnabled = false
        isAutomaticTextReplacementEnabled = false
        isAutomaticSpellingCorrectionEnabled = false
        isContinuousSpellCheckingEnabled = false
        isGrammarCheckingEnabled = false
        isAutomaticLinkDetectionEnabled = false
        isAutomaticDataDetectionEnabled = false
        isAutomaticTextCompletionEnabled = false
        smartInsertDeleteEnabled = false
        font = Self.codeFont
        typingAttributes = Self.baseAttributes
        textContainerInset = NSSize(width: 8, height: 12)
        drawsBackground = false
    }

    // 系统查找栏换成自己的：菜单里的查找命令都转给 onFind
    override func performTextFinderAction(_ sender: Any?) { forwardFind(sender) }
    override func performFindPanelAction(_ sender: Any?) { forwardFind(sender) }

    private func forwardFind(_ sender: Any?) {
        guard let tag = (sender as? NSValidatedUserInterfaceItem)?.tag,
              let action = NSTextFinder.Action(rawValue: tag) else { return }
        onFind?(action)
    }

    override func validateUserInterfaceItem(_ item: NSValidatedUserInterfaceItem) -> Bool {
        if item.action == #selector(performTextFinderAction(_:)) || item.action == #selector(performFindPanelAction(_:)) {
            return true
        }
        return super.validateUserInterfaceItem(item)
    }

    override func paste(_ sender: Any?) {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        onPaste?(text)
    }

    override func pasteAsPlainText(_ sender: Any?) { paste(sender) }
}

/// 在折叠起点行尾画出“… N 项 ]”。不能在文本视图里重写 draw：那会让它退回 TextKit 1。
final class FoldPlaceholderView: NSView {
    weak var owner: CodeTextView?
    override var isFlipped: Bool { true }
    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        guard let owner, let folding = owner.folding, let manager = owner.textLayoutManager,
              let content = manager.textContentManager else { return }
        let attributes: [NSAttributedString.Key: Any] = [
            .font: CodeTextView.codeFont, .foregroundColor: NSColor.tertiaryLabelColor,
        ]
        // 只画视口内、且本身没被外层收起的占位
        let viewport = manager.textViewportLayoutController.viewportRange
        for line in folding.folded where !folding.isHidden(line: line) {
            if let viewport, let offset = owner.lineStart?(line),
               let location = content.location(content.documentRange.location, offsetBy: offset),
               !viewport.contains(location) { continue }
            guard let text = folding.placeholder(forOpenLine: line), let offset = owner.lineStart?(line),
                  let location = content.location(content.documentRange.location, offsetBy: offset),
                  let fragment = manager.textLayoutFragment(for: location),
                  let last = fragment.textLineFragments.last else { continue }
            let frame = fragment.layoutFragmentFrame
            let bounds = last.typographicBounds
            let size = (text as NSString).size(withAttributes: attributes)
            (text as NSString).draw(at: NSPoint(
                x: owner.textContainerOrigin.x + frame.minX + bounds.maxX + 6,
                y: owner.textContainerOrigin.y + frame.minY + bounds.minY + (bounds.height - size.height) / 2),
                withAttributes: attributes)
        }
    }
}
