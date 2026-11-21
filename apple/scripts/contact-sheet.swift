#!/usr/bin/env swift
// Lays screenshots out on labelled contact sheets (JPEG), for sending a screenshot set.
//
// Usage: swift scripts/contact-sheet.swift <out.jpg> <title> <columns> <thumb-width> <png>...
// Each image is labelled with its file name (without the extension).
import AppKit

let args = CommandLine.arguments
guard args.count > 5 else {
    print("usage: contact-sheet.swift <out.jpg> <title> <columns> <thumb-width> <png>...")
    exit(1)
}
let out = URL(fileURLWithPath: args[1])
let title = args[2]
let columns = max(1, Int(args[3]) ?? 6)
let thumbW = CGFloat(Double(args[4]) ?? 260)
let files = Array(args[5...])

let images: [(String, NSImage)] = files.compactMap { path in
    guard let img = NSImage(contentsOfFile: path) else { return nil }
    return ((path as NSString).lastPathComponent.replacingOccurrences(of: ".png", with: ""), img)
}
guard let first = images.first?.1 else { print("no images"); exit(1) }
let aspect = first.size.height / max(first.size.width, 1)
let thumbH = (thumbW * aspect).rounded()
let gap: CGFloat = 20, labelH: CGFloat = 34, header: CGFloat = 70
let rows = Int((Double(images.count) / Double(columns)).rounded(.up))
let width = CGFloat(columns) * thumbW + CGFloat(columns + 1) * gap
let height = header + CGFloat(rows) * (thumbH + labelH + gap) + gap

let rep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(width), pixelsHigh: Int(height), bitsPerSample: 8,
                           samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)
NSColor(calibratedRed: 0.93, green: 0.94, blue: 0.93, alpha: 1).setFill()
NSRect(x: 0, y: 0, width: width, height: height).fill()

let titleAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 30, weight: .semibold), .foregroundColor: NSColor.black]
(title as NSString).draw(at: NSPoint(x: gap, y: height - header + 16), withAttributes: titleAttrs)
let labelAttrs: [NSAttributedString.Key: Any] = [.font: NSFont.systemFont(ofSize: 14, weight: .medium), .foregroundColor: NSColor.darkGray]

for (i, item) in images.enumerated() {
    let col = i % columns, row = i / columns
    let x = gap + CGFloat(col) * (thumbW + gap)
    let yTop = height - header - CGFloat(row) * (thumbH + labelH + gap)
    let rect = NSRect(x: x, y: yTop - thumbH, width: thumbW, height: thumbH)
    NSGraphicsContext.current?.imageInterpolation = .high
    let path = NSBezierPath(roundedRect: rect, xRadius: 14, yRadius: 14)
    NSGraphicsContext.saveGraphicsState()
    path.addClip()
    item.1.draw(in: rect)
    NSGraphicsContext.restoreGraphicsState()
    NSColor(white: 0, alpha: 0.12).setStroke()
    path.lineWidth = 1
    path.stroke()
    (item.0 as NSString).draw(in: NSRect(x: x, y: yTop - thumbH - labelH + 6, width: thumbW, height: labelH - 8), withAttributes: labelAttrs)
}
NSGraphicsContext.restoreGraphicsState()
let data = rep.representation(using: .jpeg, properties: [.compressionFactor: 0.82])!
try! data.write(to: out)
print(out.path)
