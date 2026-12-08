#!/usr/bin/env swift
// 从浅底深色的原图里抠出标志，存成带透明度的 Resources/logo.png。换标志时运行一次：
//   swift scripts/extract-logo.swift <原图路径>
import AppKit

guard CommandLine.arguments.count == 2, let source = NSImage(contentsOfFile: CommandLine.arguments[1]),
      let cg = source.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    print("用法：swift scripts/extract-logo.swift <原图路径>")
    exit(1)
}
let w = cg.width, h = cg.height
var pixels = [UInt8](repeating: 0, count: w * h * 4)
let space = CGColorSpace(name: CGColorSpace.sRGB)!
let info = CGImageAlphaInfo.premultipliedLast.rawValue
let context = CGContext(data: &pixels, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: info)!
context.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

// 亮度映射成不透明度：底色以上全透明，笔画以下全不透明，中间保留抗锯齿
var mask = [UInt8](repeating: 0, count: w * h * 4)
var minX = w, minY = h, maxX = 0, maxY = 0
for y in 0..<h {
    for x in 0..<w {
        let i = (y * w + x) * 4
        let luminance = (0.299 * Double(pixels[i]) + 0.587 * Double(pixels[i + 1]) + 0.114 * Double(pixels[i + 2])) / 255
        let alpha = min(max((0.88 - luminance) / (0.88 - 0.16), 0), 1)
        mask[i + 3] = UInt8((alpha * 255).rounded())
        if alpha > 0.5 {
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
        }
    }
}
let output = CGContext(data: &mask, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4, space: space, bitmapInfo: info)!
let box = CGRect(x: minX - 3, y: minY - 3, width: maxX - minX + 7, height: maxY - minY + 7)
let cropped = output.makeImage()!.cropping(to: box)!
let root = URL(filePath: #filePath).deletingLastPathComponent().deletingLastPathComponent()
try NSBitmapImageRep(cgImage: cropped).representation(using: .png, properties: [:])!
    .write(to: root.appending(path: "Resources/logo.png"))
print("logo \(cropped.width)x\(cropped.height)")
