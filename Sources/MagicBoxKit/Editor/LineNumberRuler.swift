import AppKit

final class LineNumberRuler: NSRulerView {
    private weak var editor: EditorController?
    private let attributes: [NSAttributedString.Key: Any] = [
        .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .regular),
        .foregroundColor: NSColor.tertiaryLabelColor,
    ]

    init(scrollView: NSScrollView, editor: EditorController) {
        self.editor = editor
        super.init(scrollView: scrollView, orientation: .verticalRuler)
        clientView = scrollView.documentView
        clipsToBounds = true
        ruleThickness = 40
    }

    @available(*, unavailable)
    required init(coder: NSCoder) { fatalError() }

    func updateThickness() {
        let digits = String(editor?.lineStarts.count ?? 1).count
        ruleThickness = max(40, CGFloat(digits) * 7 + 22)
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        drawHashMarksAndLabels(in: dirtyRect)
    }

    override func drawHashMarksAndLabels(in rect: NSRect) {
        guard let editor, let manager = editor.textView.textLayoutManager,
              let content = manager.textContentManager else { return }
        let textView = editor.textView
        let visible = textView.visibleRect
        let inset = textView.textContainerInset.height
        let start = manager.textLayoutFragment(for: CGPoint(x: 0, y: max(0, visible.minY - inset)))?
            .rangeInElement.location ?? content.documentRange.location

        manager.enumerateTextLayoutFragments(from: start, options: [.ensuresLayout]) { fragment in
            let frame = fragment.layoutFragmentFrame
            if frame.minY + inset > visible.maxY { return false }
            let offset = content.offset(from: content.documentRange.location, to: fragment.rangeInElement.location)
            let y = convert(NSPoint(x: 0, y: frame.minY + inset), from: textView).y
            let height = fragment.textLineFragments.first?.typographicBounds.height ?? frame.height
            drawLine(editor.line(at: offset), y: y, height: height)
            return true
        }
    }

    private func drawLine(_ number: Int, y: CGFloat, height: CGFloat) {
        let label = String(number) as NSString
        let size = label.size(withAttributes: attributes)
        label.draw(at: NSPoint(x: ruleThickness - size.width - 14, y: y + (height - size.height) / 2),
                   withAttributes: attributes)
    }
}
