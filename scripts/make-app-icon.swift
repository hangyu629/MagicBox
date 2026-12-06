#!/usr/bin/env swift
// 生成 Resources/AppIcon.icns：与 Alfred 工作流同款的深灰圆角底 + 白色盒子。
import AppKit

let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory.appending(path: "AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

func render(_ side: Int) -> Data {
    let bitmap = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                                  samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                                  colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: bitmap)
    let unit = CGFloat(side) / 1024
    // macOS 图标网格：1024 画布内 824 的圆角方形
    NSColor(white: 0.26, alpha: 1).setFill()
    NSBezierPath(roundedRect: NSRect(x: 100 * unit, y: 100 * unit, width: 824 * unit, height: 824 * unit),
                 xRadius: 186 * unit, yRadius: 186 * unit).fill()
    let configuration = NSImage.SymbolConfiguration(pointSize: 420 * unit, weight: .medium)
        .applying(.init(paletteColors: [.white]))
    let glyph = NSImage(systemSymbolName: "shippingbox", accessibilityDescription: nil)!
        .withSymbolConfiguration(configuration)!
    let scale = min(1, 520 * unit / max(glyph.size.width, glyph.size.height))
    let size = NSSize(width: glyph.size.width * scale, height: glyph.size.height * scale)
    glyph.draw(in: NSRect(x: (CGFloat(side) - size.width) / 2, y: (CGFloat(side) - size.height) / 2,
                          width: size.width, height: size.height))
    return bitmap.representation(using: .png, properties: [:])!
}

for base in [16, 32, 128, 256, 512] {
    try render(base).write(to: iconset.appending(path: "icon_\(base)x\(base).png"))
    try render(base * 2).write(to: iconset.appending(path: "icon_\(base)x\(base)@2x.png"))
}
let task = Process()
task.executableURL = URL(filePath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", root.appending(path: "Resources/AppIcon.icns").path]
try task.run()
task.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
exit(task.terminationStatus)
