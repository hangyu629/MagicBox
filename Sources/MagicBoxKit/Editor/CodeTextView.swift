import AppKit

/// 纯文本代码编辑视图（TextKit 2），关闭一切会改动用户字符的系统特性。
final class CodeTextView: NSTextView {
    var onPaste: ((String) -> Void)?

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

    override func paste(_ sender: Any?) {
        guard let text = NSPasteboard.general.string(forType: .string) else { return }
        onPaste?(text)
    }

    override func pasteAsPlainText(_ sender: Any?) { paste(sender) }
}
