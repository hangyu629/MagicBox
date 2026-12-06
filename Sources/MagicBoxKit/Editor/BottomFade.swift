import AppKit

/// 让滚动视图靠近底部的内容渐隐，悬浮控件下方不叠任何实色层，透明窗口上也成立。
@MainActor final class BottomFade: NSObject {
    private let mask = CAGradientLayer()
    private weak var scrollView: NSScrollView?
    private let height: CGFloat = 86

    private static var key: UInt8 = 0

    static func attach(to scrollView: NSScrollView) {
        let fade = BottomFade()
        fade.scrollView = scrollView
        scrollView.wantsLayer = true
        scrollView.postsFrameChangedNotifications = true
        NotificationCenter.default.addObserver(fade, selector: #selector(update),
                                               name: NSView.frameDidChangeNotification, object: scrollView)
        // 随滚动视图一起存活
        objc_setAssociatedObject(scrollView, &key, fade, .OBJC_ASSOCIATION_RETAIN)
        fade.update()
    }

    @objc private func update() {
        guard let scrollView, let layer = scrollView.layer else { return }
        let size = scrollView.bounds.size
        guard size.height > height else {
            layer.mask = nil
            return
        }
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        mask.frame = CGRect(origin: .zero, size: size)
        // 翻转视图里图层 y 向下增长，底部是 1
        let flipped = layer.contentsAreFlipped()
        let solid = CGColor(gray: 0, alpha: 1), faint = CGColor(gray: 0, alpha: 0.08), none = CGColor(gray: 0, alpha: 0)
        let start = 1 - height / size.height, middle = 1 - height * 0.6 / size.height
        mask.startPoint = CGPoint(x: 0.5, y: flipped ? 0 : 1)
        mask.endPoint = CGPoint(x: 0.5, y: flipped ? 1 : 0)
        mask.colors = [solid, solid, faint, none]
        mask.locations = [0, NSNumber(value: start), NSNumber(value: middle), 1]
        layer.mask = mask
        CATransaction.commit()
    }
}
