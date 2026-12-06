import AppKit
import SwiftUI

/// 窗口透明度。只作用于背景，文字不受影响。
public enum Appearance {
    public static let transparencyKey = "window.transparency"
    static let maximum = 1.0

    static func clamp(_ value: Double) -> Double { min(max(value, 0), maximum) }

    /// 快捷键每次调 10%。
    public static func stepped(_ value: Double, by steps: Int) -> Double {
        clamp(((value + Double(steps) * 0.1) * 100).rounded() / 100)
    }

    static func backgroundOpacity(transparency: Double, reduceTransparency: Bool) -> Double {
        reduceTransparency ? 1 : ((1 - clamp(transparency)) * 100).rounded() / 100
    }
}

/// 整个窗口的底：系统模糊窗口背后的内容，上面只盖一层按透明度调节的底色。
struct WindowBackdrop: View {
    @AppStorage(Appearance.transparencyKey) private var transparency = 0.0
    @AppStorage(Palette.key) private var palette = Palette.standard.rawValue
    @Environment(\.accessibilityReduceTransparency) private var reduce

    var body: some View {
        let opacity = Appearance.backgroundOpacity(transparency: transparency, reduceTransparency: reduce)
        Color(nsColor: Palette(stored: palette).color(.background))
            .opacity(opacity)
            .background(TransparentWindow(blur: opacity < 1))
            .ignoresSafeArea()
    }
}

/// 公开的模糊材质都自带灰白底色，不够通透。这里用系统私有的窗口背景模糊（终端类应用常用），
/// 底色完全自控。取不到该接口时只是不模糊。上架 App Store 前需要替换。
enum WindowBlur {
    private typealias Connection = @convention(c) () -> Int32
    private typealias SetRadius = @convention(c) (Int32, Int, Int32) -> Int32

    @MainActor static func set(radius: Int32, for window: NSWindow) {
        let all = UnsafeMutableRawPointer(bitPattern: -2) // RTLD_DEFAULT
        guard window.windowNumber > 0,
              let connection = dlsym(all, "CGSMainConnectionID"),
              let setRadius = dlsym(all, "CGSSetWindowBackgroundBlurRadius") else { return }
        _ = unsafeBitCast(setRadius, to: SetRadius.self)(
            unsafeBitCast(connection, to: Connection.self)(), window.windowNumber, radius)
    }
}

/// 让所在窗口透出背后内容，并按需模糊。
private struct TransparentWindow: NSViewRepresentable {
    let blur: Bool

    final class Probe: NSView {
        var blur = false { didSet { apply() } }

        override func viewDidMoveToWindow() {
            apply()
            // 刚挂上时窗口可能还没有编号
            DispatchQueue.main.async { [weak self] in self?.apply() }
        }

        private func apply() {
            guard let window else { return }
            window.isOpaque = false
            // 全透明会让点击穿过窗口，也模糊不到，留一点点底色
            window.backgroundColor = NSColor.windowBackgroundColor.withAlphaComponent(0.001)
            WindowBlur.set(radius: blur ? 30 : 0, for: window)
        }
    }

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) { view.blur = blur }
}

/// 浅色、深色或跟随系统。
public enum Theme: String, CaseIterable {
    case system, light, dark
    public static let key = "window.theme"

    public init(stored: String?) {
        self = stored.flatMap(Theme.init(rawValue:)) ?? .system
    }

    var title: String {
        switch self {
        case .system: "跟随系统"
        case .light: "浅色"
        case .dark: "深色"
        }
    }

    var appearanceName: NSAppearance.Name? {
        switch self {
        case .system: nil
        case .light: .aqua
        case .dark: .darkAqua
        }
    }

    /// 作用于整个应用（主窗口和设置窗口）。
    @MainActor public func apply() {
        NSApp.appearance = appearanceName.flatMap { NSAppearance(named: $0) }
    }
}
