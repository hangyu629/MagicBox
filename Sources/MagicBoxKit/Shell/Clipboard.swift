import AppKit

/// 复制并让按钮短暂显示“已复制”。
@MainActor @Observable final class CopyFeedback {
    private(set) var id: String?

    func copy(_ value: String, id: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(value, forType: .string)
        self.id = id
        Task {
            try? await Task.sleep(for: .milliseconds(1200))
            if self.id == id { self.id = nil }
        }
    }
}
