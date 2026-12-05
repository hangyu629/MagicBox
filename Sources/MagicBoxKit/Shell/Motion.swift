import AppKit
import SwiftUI

/// 全应用的动效参数。时长控制在 150–250 毫秒，遵从“减弱动态效果”。
enum Motion {
    static let duration = 0.18
    static let quick = Animation.easeOut(duration: 0.15)
    static let standard = Animation.spring(duration: 0.22, bounce: 0.12)
    /// 超过这个大小的内容不做淡入，避免掉帧。
    private static let crossfadeLimit = 200_000

    static func shouldCrossfade(bytes: Int, reduceMotion: Bool) -> Bool {
        !reduceMotion && bytes <= crossfadeLimit
    }

    @MainActor static var reduceMotion: Bool {
        NSWorkspace.shared.accessibilityDisplayShouldReduceMotion
    }

    /// 让视图下一次内容变化以淡入淡出呈现。不阻塞输入。
    @MainActor static func crossfade(_ view: NSView, bytes: Int) {
        guard view.window != nil, shouldCrossfade(bytes: bytes, reduceMotion: reduceMotion) else { return }
        view.wantsLayer = true
        let transition = CATransition()
        transition.type = .fade
        transition.duration = duration
        view.layer?.add(transition, forKey: "crossfade")
    }
}
