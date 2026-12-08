#!/usr/bin/env swift
// 由 Resources/logo.png 生成应用图标：默认米白底深色标志，另出一张反色版。
import AppKit

let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
let iconset = FileManager.default.temporaryDirectory.appending(path: "AppIcon-\(UUID().uuidString).iconset")
try FileManager.default.createDirectory(at: iconset, withIntermediateDirectories: true)

let logo = NSImage(contentsOf: root.appending(path: "Resources/logo.png"))!
let ink = NSColor(srgbRed: 0x11 / 255, green: 0x13 / 255, blue: 0x17 / 255, alpha: 1)
let paper = NSColor(srgbRed: 0xf3 / 255, green: 0xf0 / 255, blue: 0xe6 / 255, alpha: 1)

func render(_ side: Int, background: NSColor, foreground: NSColor) -> Data {
    func bitmap() -> NSBitmapImageRep {
        NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: side, pixelsHigh: side, bitsPerSample: 8,
                         samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
                         colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    }
    let unit = CGFloat(side) / 1024
    // 标志先单独着色
    let tinted = bitmap()
    NSGraphicsContext.saveGraphicsState()
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: tinted)
    NSGraphicsContext.current?.imageInterpolation = .high
    let width = 590 * unit, height = width * logo.size.height / logo.size.width
    let frame = NSRect(x: (CGFloat(side) - width) / 2, y: (CGFloat(side) - height) / 2, width: width, height: height)
    logo.draw(in: frame)
    foreground.setFill()
    NSRect(x: 0, y: 0, width: side, height: side).fill(using: .sourceIn)
    NSGraphicsContext.restoreGraphicsState()

    let result = bitmap()
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: result)
    // macOS 图标网格：1024 画布内 824 的圆角方形
    background.setFill()
    NSBezierPath(roundedRect: NSRect(x: 100 * unit, y: 100 * unit, width: 824 * unit, height: 824 * unit),
                 xRadius: 186 * unit, yRadius: 186 * unit).fill()
    tinted.draw(in: NSRect(x: 0, y: 0, width: side, height: side), from: .zero, operation: .sourceOver,
                fraction: 1, respectFlipped: false, hints: nil)
    return result.representation(using: .png, properties: [:])!
}

// 运行时切换用的两张大图
try render(1024, background: paper, foreground: ink).write(to: root.appending(path: "Resources/icon-light.png"))
try render(1024, background: ink, foreground: paper).write(to: root.appending(path: "Resources/icon-dark.png"))
// Alfred 工作流图标与应用一致
try render(256, background: paper, foreground: ink).write(to: root.appending(path: "integrations/alfred/icon.png"))

for base in [16, 32, 128, 256, 512] {
    try render(base, background: paper, foreground: ink).write(to: iconset.appending(path: "icon_\(base)x\(base).png"))
    try render(base * 2, background: paper, foreground: ink).write(to: iconset.appending(path: "icon_\(base)x\(base)@2x.png"))
}
let task = Process()
task.executableURL = URL(filePath: "/usr/bin/iconutil")
task.arguments = ["-c", "icns", iconset.path, "-o", root.appending(path: "Resources/AppIcon.icns").path]
try task.run()
task.waitUntilExit()
try? FileManager.default.removeItem(at: iconset)
exit(task.terminationStatus)
