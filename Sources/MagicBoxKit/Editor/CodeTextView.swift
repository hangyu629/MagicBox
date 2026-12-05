import AppKit

/// 纯文本代码编辑视图（TextKit 2），关闭一切会改动用户字符的系统特性。
final class CodeTextView: NSTextView {
    var onPaste: ((String) -> Void)?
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
        usesFindBar = true
        isIncrementalSearchingEnabled = true
        font = Self.codeFont
        typingAttributes = Self.baseAttributes
        textContainerInset = NSSize(width: 8, height: 12)
        drawsBackground = false
    }

    override func showFindIndicator(for range: NSRange) {
        folding?.reveal(range.location)
        super.showFindIndicator(for: range)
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
        for line in folding.folded {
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
