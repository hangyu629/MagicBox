import Foundation
import JSONCore
import Observation

@MainActor @Observable final class JSONModel {
    var text: String {
        didSet {
            revision += 1
            document = nil
            repaired = nil
            scheduleSave()
        }
    }
    private(set) var revision = 0
    /// 光标位置（UTF-16），用于显示当前路径。
    var cursor = 0
    /// 随校验在后台算好，状态栏不必每次遍历全文。
    private(set) var lineCount = 0
    private(set) var byteCount = 0
    /// nil 表示空内容或仍在解析。
    private(set) var document: Result<JSONNode, JSONParseError>?

    /// 内容非法但能推断修复时的结果。
    private(set) var repaired: String?

    /// 校验结果更新后通知（提取面板据此重新统计）。
    @ObservationIgnored var onValidated: (() -> Void)?
    @ObservationIgnored private let fileURL: URL
    @ObservationIgnored private let defaults: UserDefaults
    @ObservationIgnored private var saveTask: Task<Void, Never>?

    init(fileURL: URL = JSONModel.defaultFileURL, defaults: UserDefaults = .standard) {
        self.fileURL = fileURL
        self.defaults = defaults
        text = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? ""
    }

    static var defaultFileURL: URL {
        URL.applicationSupportDirectory.appending(path: "MagicBox/json.txt")
    }

    var indent: Int {
        defaults.integer(forKey: "json.indent") == 4 ? 4 : 2
    }

    func validate() async {
        let (current, source) = (revision, text)
        guard !source.isEmpty else { return }
        let (result, lines, bytes, fix) = await Task.detached(priority: .userInitiated) {
            let result = Result { () throws(JSONParseError) in try JSONParser.parse(source) }
            let fix: String? = if case .failure = result { JSONRepair.suggestion(source) } else { nil }
            return (result, source.utf8.reduce(1) { $1 == 0x0A ? $0 + 1 : $0 }, source.utf8.count, fix)
        }.value
        guard current == revision else { return }
        (lineCount, byteCount) = (lines, bytes)
        apply(result, for: current)
        repaired = fix
    }

    /// 文本在解析期间变过，则丢弃旧结果。
    func apply(_ result: Result<JSONNode, JSONParseError>, for revision: Int) {
        guard revision == self.revision else { return }
        if case .failure(let error) = result, error.reason == .empty {
            document = nil
        } else {
            document = result
        }
        onValidated?()
    }

    var root: JSONNode? {
        if case .success(let node) = document { node } else { nil }
    }

    func formatted() -> String? { root.map { JSONNested.format($0, indent: indent) } }
    func minified() -> String? { root.map(JSONFormatter.minify) }

    static func shouldAutoFormat(existing: String, selection: NSRange) -> Bool {
        existing.allSatisfy(\.isWhitespace)
            || (selection.location == 0 && selection.length == existing.utf16.count)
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
        try? FileManager.default.createDirectory(at: fileURL.deletingLastPathComponent(),
                                                 withIntermediateDirectories: true)
        try? text.write(to: fileURL, atomically: true, encoding: .utf8)
    }
}
