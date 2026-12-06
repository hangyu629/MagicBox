import Foundation
import Observation

@MainActor @Observable final class DiffModel {
    var left: String { didSet { scheduleSave() } }
    var right: String { didSet { scheduleSave() } }
    var ignoreWhitespace = false
    var result = DiffResult()

    @ObservationIgnored private let directory: URL
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "MagicBox")) {
        self.directory = directory
        left = (try? String(contentsOf: directory.appending(path: "diff-left.txt"), encoding: .utf8)) ?? ""
        right = (try? String(contentsOf: directory.appending(path: "diff-right.txt"), encoding: .utf8)) ?? ""
    }

    private func scheduleSave() {
        saveTask?.cancel()
        saveTask = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(600))
            guard !Task.isCancelled else { return }
            self?.flush()
        }
    }

    /// 立即写盘。内容只存本机。
    func flush() {
        saveTask?.cancel()
        try? FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try? left.write(to: directory.appending(path: "diff-left.txt"), atomically: true, encoding: .utf8)
        try? right.write(to: directory.appending(path: "diff-right.txt"), atomically: true, encoding: .utf8)
    }
}
