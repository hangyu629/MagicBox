import AppKit
import SwiftUI

/// 配色方案，与浅色 / 深色相互独立。默认方案沿用系统颜色。
public enum Palette: String, CaseIterable, Sendable {
    case standard, olive, claude

    public static let key = "window.palette"
    static let didChange = Notification.Name("MagicBoxPaletteDidChange")

    public init(stored: String?) {
        self = stored.flatMap(Palette.init(rawValue:)) ?? .standard
    }

    static var current: Palette { Palette(stored: UserDefaults.standard.string(forKey: key)) }

    var title: String {
        switch self {
        case .standard: "默认"
        case .olive: "橄榄"
        case .claude: "Claude"
        }
    }

    enum Role: Sendable { case background, sidebar, accent, key, string, number, literal, punctuation }

    /// (浅色, 深色)
    private func values(_ role: Role) -> (Int, Int)? {
        switch (self, role) {
        case (.standard, _), (_, .punctuation): nil
        case (.olive, .background): (0xf6f5ec, 0x1f2118)
        case (.olive, .sidebar): (0xebeadb, 0x272a1e)
        case (.olive, .accent): (0x6b7a3a, 0xa3b565)
        case (.olive, .key): (0x5f6e2f, 0xb7c97a)
        case (.olive, .string): (0xa4532f, 0xe0956f)
        case (.olive, .number): (0x3d6a73, 0x8fbcc2)
        case (.olive, .literal): (0x8a6d1f, 0xd9bd6a)
        case (.claude, .background): (0xfaf9f5, 0x262624)
        case (.claude, .sidebar): (0xf0eee6, 0x1f1e1d)
        case (.claude, .accent): (0xd97757, 0xd97757)
        case (.claude, .key): (0xb35a3a, 0xe5906f)
        case (.claude, .string): (0x667a45, 0xa3b57a)
        case (.claude, .number): (0x4a7aa8, 0x8fb4d9)
        case (.claude, .literal): (0x8a5fa0, 0xc4a0d6)
        }
    }

    func color(_ role: Role) -> NSColor {
        guard let (light, dark) = values(role) else {
            return switch role {
            case .background, .sidebar: .textBackgroundColor
            case .accent: .controlAccentColor
            case .key: .systemPurple
            case .string: .systemRed
            case .number: .systemBlue
            case .literal: .systemOrange
            case .punctuation: .secondaryLabelColor
            }
        }
        return NSColor(name: nil) { appearance in
            let hex = appearance.bestMatch(from: [.aqua, .darkAqua]) == .darkAqua ? dark : light
            return NSColor(srgbRed: CGFloat(hex >> 16 & 0xff) / 255, green: CGFloat(hex >> 8 & 0xff) / 255,
                           blue: CGFloat(hex & 0xff) / 255, alpha: 1)
        }
    }

    /// 默认方案返回 nil：沿用系统强调色。
    var accent: NSColor? { self == .standard ? nil : color(.accent) }
}

extension NSTextView {
    /// 选区跟着配色走。
    func applyPaletteSelection() {
        selectedTextAttributes = Palette.current.accent.map { [.backgroundColor: $0.withAlphaComponent(0.28)] }
            ?? [.backgroundColor: NSColor.selectedTextBackgroundColor]
    }
}
