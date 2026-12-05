import AppKit
import SwiftUI
import Testing
@testable import MagicBoxKit

private func sample(bytes: Int) -> String {
    var items: [String] = [], size = 0, n = 0
    while size < bytes {
        let item = #"{"id":\#(n),"name":"item \#(n)","tags":["a","b"],"price":12.50,"ok":true}"#
        items.append(item); size += item.utf8.count + 1; n += 1
    }
    return "[" + items.joined(separator: ",") + "]"
}

@MainActor private final class Beat {
    var worst = Duration.zero
    private var task: Task<Void, Never>?
    func start() {
        worst = .zero
        task = Task { @MainActor in
            let clock = ContinuousClock(); var last = clock.now
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(5))
                let now = clock.now; worst = max(worst, now - last); last = now
            }
        }
    }
    func stop() -> Duration { task?.cancel(); return worst }
}

/// 手动运行：MAGICBOX_BENCH=1 swift test -c release --filter uiBenchmarks
@MainActor @Test(.enabled(if: ProcessInfo.processInfo.environment["MAGICBOX_BENCH"] != nil))
func uiBenchmarks() async throws {
    NSApplication.shared.setActivationPolicy(.accessory)
    let clock = ContinuousClock()
    for (name, bytes) in [("1MB", 1_048_576), ("10MB", 10_485_760)] {
        let model = tempModel()
        let tool = JSONTool(model: model)
        let editor = tool.editor
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 600), styleMask: [.titled], backing: .buffered, defer: false)
        window.contentView = editor.scrollView
        window.orderFrontRegardless()
        try await Task.sleep(for: .milliseconds(300))
        let text = sample(bytes: bytes)
        let beat = Beat(); beat.start()
        try await Task.sleep(for: .milliseconds(20))
        let start = clock.now
        await editor.paste(text).value
        window.displayIfNeeded()
        print(name, "paste->formatted", clock.now - start, "lines", editor.lineStarts.count)
        await editor.refreshTask?.value
        window.displayIfNeeded()
        print(name, "paste->highlighted", clock.now - start)
        try await Task.sleep(for: .milliseconds(500))
        print(name, "worst main stall", beat.stop())
        var d = clock.measure { editor.textView.insertText(" ", replacementRange: NSRange(location: 1, length: 0)); window.displayIfNeeded() }
        print(name, "one keystroke", d)
        await editor.refreshTask?.value
        d = clock.measure { editor.textView.scrollRangeToVisible(NSRange(location: editor.textView.string.utf16.count / 2, length: 0)); window.displayIfNeeded() }
        print(name, "scroll to middle", d)
        d = clock.measure { editor.folding.toggle(openLine: 2); window.displayIfNeeded() }
        print(name, "fold", d)
        d = clock.measure { _ = tool.actions; _ = tool.status }
        print(name, "status+actions", d)
        d = clock.measure { tool.show(.tree) }
        print(name, "tree build", d, "rows", tool.tree?.rows.count ?? 0)
        window.orderOut(nil)
    }
    let model = tempModel()
    model.text = String(repeating: "[", count: 100_000) + String(repeating: "]", count: 100_000)
    let tool = JSONTool(model: model)
    await tool.editor.refreshTask?.value
    print("10万层嵌套", tool.status?.text ?? "-")
}
