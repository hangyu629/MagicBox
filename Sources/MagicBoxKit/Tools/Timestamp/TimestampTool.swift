import AppKit
import SwiftUI

@MainActor @Observable final class TimestampTool: Tool {
    let id = "timestamp"
    let name = "时间戳"
    let symbol = "clock"
    let keywords = ["timestamp", "time", "date", "时间", "日期", "unix", "epoch"]

    var input: String { didSet { defaults.set(input, forKey: "timestamp.input") } }
    /// 不带时区的日期按 UTC 解读。
    var assumeUTC: Bool { didSet { defaults.set(assumeUTC, forKey: "timestamp.utc") } }
    /// 最近复制的行，用于显示“已复制”。
    private(set) var copied: String?
    @ObservationIgnored private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
        input = defaults.string(forKey: "timestamp.input") ?? ""
        assumeUTC = defaults.bool(forKey: "timestamp.utc")
    }

    var result: ParsedTime? { TimeParser.parse(input, zone: assumeUTC ? .gmt : .current) }

    var rows: [TimeRow] { result.map { TimeParser.rows($0, now: Date(), local: .current) } ?? [] }

    /// ⌘↩ 复制的那一项：输入时间戳给本地时间，输入日期给秒。
    var primary: TimeRow? {
        guard let result else { return nil }
        return rows.first { $0.label == (result.isTimestamp ? "本地时间" : "秒") }
    }

    func detect(_ text: String) -> Double {
        guard text.utf8.count < 64, let time = TimeParser.parse(text, zone: .current) else { return 0 }
        return time.isTimestamp && text.trimmingCharacters(in: .whitespaces).count < 10 ? 0.2 : 0.9
    }

    func accept(_ text: String) {
        input = text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func makeView() -> AnyView { AnyView(TimestampView(tool: self)) }

    func fillNow() { input = String(Int64(Date().timeIntervalSince1970)) }

    func copy(_ value: String, id: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        copied = id
        Task {
            try? await Task.sleep(for: .milliseconds(1200))
            if copied == id { copied = nil }
        }
    }

    var actions: [ToolAction] {
        [
            ToolAction(id: "now", title: "现在") { [weak self] in self?.fillNow() },
            ToolAction(id: "utc", title: assumeUTC ? "按 UTC 解读 ✓" : "按 UTC 解读") { [weak self] in
                self?.assumeUTC.toggle()
            },
            ToolAction(id: "clear", title: "清空", isEnabled: !input.isEmpty) { [weak self] in self?.input = "" },
            ToolAction(id: "copy", title: copied == "primary" ? "已复制 ✓" : "复制 ⌘↩",
                       shortcut: KeyboardShortcut(.return, modifiers: .command),
                       isEnabled: primary != nil) { [weak self] in
                if let row = self?.primary { self?.copy(row.value, id: "primary") }
            },
        ]
    }

    var status: ToolStatus? {
        guard !input.isEmpty else { return nil }
        guard let result else { return ToolStatus(isError: true, text: "无法识别，试试时间戳或 2026-12-05 19:17:00") }
        let note = result.isTimestamp ? "" : assumeUTC ? "，无时区按 UTC" : "，无时区按本地"
        return ToolStatus(isError: false, text: "识别为\(result.kind)\(note)")
    }
}
