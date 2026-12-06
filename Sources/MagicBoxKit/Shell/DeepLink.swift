import AppKit

extension AppState {
    /// 低于它就当认不出，不乱猜。
    private static let confidence = 0.3

    /// 处理 magicbox://工具id 与 magicbox://clipboard（识别剪贴板内容并填入对应工具）。
    /// 链接可能来自任何地方，只认已登记的工具；内容由应用自己读剪贴板，不经过链接。
    @discardableResult
    public func open(_ url: URL, clipboard: () -> String? = { NSPasteboard.general.string(forType: .string) }) -> Bool {
        guard url.scheme == "magicbox" else { return false }
        if url.host() == "clipboard" {
            recognise(clipboard() ?? "")
            return true
        }
        guard let tool = tools.first(where: { $0.id == url.host() }) else { return false }
        selectedID = tool.id
        isPaletteShown = false
        return true
    }

    private func recognise(_ text: String) {
        let best = tools.map { ($0, $0.detect(text)) }.max { $0.1 < $1.1 }
        guard !text.isEmpty, let (tool, score) = best, score >= Self.confidence else {
            // 认不出就让用户自己选
            isPaletteShown = true
            return
        }
        selectedID = tool.id
        isPaletteShown = false
        tool.accept(text)
    }
}

/// 给 Alfred 脚本过滤器读的工具列表；应用启动时写到本机，新增工具自动出现。
public enum AlfredList {
    public static var directory: URL { URL.applicationSupportDirectory.appending(path: "MagicBox") }

    @MainActor static func data(for tools: [any Tool], iconsIn folder: URL = directory.appending(path: "icons")) -> Data {
        func item(_ id: String, _ title: String, _ subtitle: String, _ words: [String]) -> [String: Any] {
            ["uid": id, "title": title, "subtitle": subtitle, "arg": "magicbox://\(id)",
             "match": words.joined(separator: " "),
             "icon": ["path": folder.appending(path: "\(id).png").path(percentEncoded: false)]]
        }
        let smart = item("clipboard", "智能识别剪贴板", "判断内容类型并打开对应工具",
                         ["智能", "识别", "剪贴板", "clipboard", "paste", "粘贴"])
        let items = [smart] + tools.map { item($0.id, $0.name, "打开", [$0.name, $0.id] + $0.keywords) }
        return (try? JSONSerialization.data(withJSONObject: ["items": items], options: [.sortedKeys])) ?? Data()
    }

    @MainActor public static func write(_ tools: [any Tool], to folder: URL = directory) {
        let icons = folder.appending(path: "icons")
        try? FileManager.default.createDirectory(at: icons, withIntermediateDirectories: true)
        for (id, symbol) in tools.map({ ($0.id, $0.symbol) }) + [("clipboard", "doc.on.clipboard")] {
            try? icon(symbol: symbol)?.write(to: icons.appending(path: "\(id).png"), options: .atomic)
        }
        try? data(for: tools, iconsIn: icons).write(to: folder.appending(path: "alfred.json"), options: .atomic)
    }

    /// 单色扁平图标：深灰圆角底、白色符号，深浅主题都看得清。
    static func icon(symbol: String) -> Data? {
        let side = 256
        let configuration = NSImage.SymbolConfiguration(pointSize: 112, weight: .medium)
            .applying(.init(paletteColors: [.white]))
        guard let glyph = NSImage(systemSymbolName: symbol, accessibilityDescription: nil)?
                .withSymbolConfiguration(configuration),
              let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side,
                                            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)
        else { return nil }
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
        NSColor(white: 0.26, alpha: 1).setFill()
        NSBezierPath(roundedRect: NSRect(x: 16, y: 16, width: 224, height: 224), xRadius: 52, yRadius: 52).fill()
        // 太宽的符号等比缩进底框
        let scale = min(1, 156 / max(glyph.size.width, glyph.size.height))
        let size = NSSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
        glyph.draw(in: NSRect(x: (256 - size.width) / 2, y: (256 - size.height) / 2,
                              width: size.width, height: size.height))
        return bitmap.representation(using: .png, properties: [:])
    }
}
