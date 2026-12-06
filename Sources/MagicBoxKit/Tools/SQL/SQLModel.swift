import Foundation
import Observation

@MainActor @Observable final class SQLModel {
    /// 超过它的内容等停下输入再解析和上色。
    static let immediateLimit = 20_000

    var text: String { didSet { scheduleAnalysis(); scheduleSave() } }
    private(set) var error: SQLError?
    private(set) var statements = 0
    private(set) var lineCount = 0
    private(set) var byteCount = 0
    var uppercase: Bool { didSet { defaults.set(uppercase, forKey: "sql.uppercase") } }

    @ObservationIgnored private let file: URL
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var saveTask: Task<Void, Never>?
    @ObservationIgnored private var analysis: Task<Void, Never>?

    init(directory: URL = URL.applicationSupportDirectory.appending(path: "MagicBox"), defaults: UserDefaults = .standard) {
        file = directory.appending(path: "sql.txt")
        self.defaults = defaults
        uppercase = defaults.object(forKey: "sql.uppercase") as? Bool ?? true
        text = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
        analyze()
    }

    var indent: Int { defaults.integer(forKey: "json.indent") == 4 ? 4 : 2 }
    var isValid: Bool { error == nil && statements > 0 }

    private func scheduleAnalysis() {
        analysis?.cancel()
        guard text.utf8.count > Self.immediateLimit else { return analyze() }
        analysis = Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(150))
            if !Task.isCancelled { self?.analyze() }
        }
    }

    private func analyze() {
        lineCount = text.utf8.reduce(1) { $1 == 0x0A ? $0 + 1 : $0 }
        byteCount = text.utf8.count
        do {
            statements = try SQLFormatter.statementCount(text)
            error = nil
        } catch let failure {
            statements = 0
            error = failure
        }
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
        try? FileManager.default.createDirectory(at: file.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? text.write(to: file, atomically: true, encoding: .utf8)
    }
}
