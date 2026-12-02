// Draws the artwork for Taskeni's disk image in the site's branding (taskeni.app): the window background
// (1x and 2x) and the app icon at 1024 px for the volume icon.
//
//   swift render.swift <Taskeni.app> <out-dir>
//
// Writes background.png, background@2x.png and icon-1024.png to out-dir. Layout constants must match
// settings.py (window size and icon centres, in Finder's top-left coordinates).
//
// The look follows the site: the pale sage paper (#EEF0EE), near-black ink (#1E2120), Geist in light weights,
// the brand yellow of the mark (#F8E77F) and the site's soft blush, green and blue tints. The hop from the app
// to Applications climbs in steps, like the Taskeni mark.
import AppKit

let args = CommandLine.arguments
guard args.count >= 3 else { FileHandle.standardError.write("usage: render.swift <Taskeni.app> <out-dir>\n".data(using: .utf8)!); exit(2) }
let appPath = URL(fileURLWithPath: args[1]).standardizedFileURL.path, outDir = URL(fileURLWithPath: args[2])
let here = URL(fileURLWithPath: #filePath).deletingLastPathComponent()

// The window is taller than the design (which ends near y 400) so Finder's tab and status bars, which many
// people have on, never cover it; without them the extra paper just shows below.
let W: CGFloat = 640, H: CGFloat = 520
let appCenter = CGPoint(x: 180, y: 180), appsCenter = CGPoint(x: 460, y: 180)

func hex(_ s: String, _ a: CGFloat = 1) -> NSColor {
    let v = UInt32(s.dropFirst(), radix: 16)!
    return NSColor(srgbRed: CGFloat((v >> 16) & 0xFF) / 255, green: CGFloat((v >> 8) & 0xFF) / 255, blue: CGFloat(v & 0xFF) / 255, alpha: a)
}
// src/site/site.css
let page = hex("#EEF0EE"), soft = hex("#F6F7F6"), ink = hex("#1E2120"), ink3 = hex("#636B66")
let yellow = hex("#F8E77F"), blush = hex("#F7E6DE"), green = hex("#B4D18E"), blue = hex("#A9D0D4")

// Geist, the site's typeface (OFL, fonts/Geist-OFL.txt), variable weight.
func geist(_ size: CGFloat, weight: CGFloat) -> NSFont {
    let url = here.appendingPathComponent("fonts/Geist.woff2")
    guard let d = (CTFontManagerCreateFontDescriptorsFromURL(url as CFURL) as? [CTFontDescriptor])?.first else {
        FileHandle.standardError.write("render.swift: missing font \(url.path)\n".data(using: .utf8)!); exit(1)
    }
    let w = CTFontDescriptorCreateCopyWithAttributes(d, [kCTFontVariationAttribute: [0x7767_6874: weight]] as CFDictionary)
    return CTFontCreateWithFontDescriptor(w, size, nil) as NSFont
}
guard let logo = NSImage(contentsOf: here.appendingPathComponent("taskeni-logo.svg")) else {
    FileHandle.standardError.write("render.swift: can't read taskeni-logo.svg\n".data(using: .utf8)!); exit(1)
}

// MARK: volume icon

let iconRep = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: 1024, pixelsHigh: 1024, bitsPerSample: 8, samplesPerPixel: 4,
                               hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
iconRep.size = NSSize(width: 1024, height: 1024)
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: iconRep)
NSWorkspace.shared.icon(forFile: appPath).draw(in: NSRect(x: 0, y: 0, width: 1024, height: 1024), from: .zero, operation: .copy, fraction: 1)
NSGraphicsContext.restoreGraphicsState()
try iconRep.representation(using: .png, properties: [:])!.write(to: outDir.appendingPathComponent("icon-1024.png"))

// MARK: background

func render(scale: CGFloat, to file: String) throws {
    let r = NSBitmapImageRep(bitmapDataPlanes: nil, pixelsWide: Int(W * scale), pixelsHigh: Int(H * scale), bitsPerSample: 8,
                             samplesPerPixel: 4, hasAlpha: true, isPlanar: false, colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0)!
    r.size = NSSize(width: W, height: H)
    NSGraphicsContext.saveGraphicsState()
    let cg = NSGraphicsContext(bitmapImageRep: r)!.cgContext
    // Finder's coordinates: origin top-left.
    cg.translateBy(x: 0, y: H); cg.scaleBy(x: 1, y: -1)
    NSGraphicsContext.current = NSGraphicsContext(cgContext: cg, flipped: true)

    // Paper, as on the site.
    NSGradient(starting: soft, ending: page)!.draw(in: NSRect(x: 0, y: 0, width: W, height: H), angle: 90)

    // Soft light in the brand colours: the mark's yellow pooling behind the icons, the site's tints in the corners.
    func glow(_ c: NSColor, at p: CGPoint, radius: CGFloat, alpha: CGFloat) {
        NSGradient(colors: [c.withAlphaComponent(alpha), c.withAlphaComponent(alpha * 0.4), c.withAlphaComponent(0)],
                   atLocations: [0, 0.5, 1], colorSpace: .sRGB)!
            .draw(fromCenter: p, radius: 0, toCenter: p, radius: radius, options: [])
    }
    glow(yellow, at: CGPoint(x: W / 2, y: 182), radius: 330, alpha: 0.55)
    glow(blush, at: CGPoint(x: W - 20, y: 10), radius: 260, alpha: 0.95)
    glow(blue, at: CGPoint(x: 0, y: 30), radius: 220, alpha: 0.28)
    glow(green, at: CGPoint(x: 30, y: H - 40), radius: 240, alpha: 0.30)
    glow(blush, at: CGPoint(x: W - 40, y: H - 20), radius: 200, alpha: 0.6)

    // A fine dot grid, fading away from the centre.
    for gy in stride(from: CGFloat(14), to: H, by: 14) {
        for gx in stride(from: CGFloat(14), to: W, by: 14) {
            let a = max(0, 0.09 * (1 - hypot(gx - W / 2, (gy - 185) * 1.5) / 320))
            guard a > 0.005 else { continue }
            ink.withAlphaComponent(a).setFill()
            NSBezierPath(ovalIn: NSRect(x: gx - 0.6, y: gy - 0.6, width: 1.2, height: 1.2)).fill()
        }
    }

    // A white card holding the two icons, like the site's panels.
    let card = NSRect(x: 52, y: 72, width: W - 104, height: 220)
    let tray = NSBezierPath(roundedRect: card, xRadius: 24, yRadius: 24)
    NSGraphicsContext.saveGraphicsState()
    let shadow = NSShadow()
    shadow.shadowColor = hex("#1B1A14", 0.10); shadow.shadowBlurRadius = 30; shadow.shadowOffset = NSSize(width: 0, height: -12)
    shadow.set()
    NSColor(white: 1, alpha: 0.5).setFill(); tray.fill()
    NSGraphicsContext.restoreGraphicsState()
    NSGradient(colors: [NSColor(white: 1, alpha: 0.6), NSColor(white: 1, alpha: 0.25)])!.draw(in: tray, angle: -90)
    hex("#1B1A14", 0.08).setStroke(); tray.lineWidth = 1; tray.stroke()
    let inner = NSBezierPath(roundedRect: card.insetBy(dx: 1.5, dy: 1.5), xRadius: 22.5, yRadius: 22.5)
    NSColor(white: 1, alpha: 0.9).setStroke(); inner.lineWidth = 1; inner.stroke()

    // The hop: a dotted staircase climbing from the app to Applications, like the mark, ending in a chevron.
    let x0 = appCenter.x + 80, x1 = appsCenter.x - 90, yLow = appCenter.y + 18, yHigh = appCenter.y - 22
    let run = (x1 - x0) / 3, rise = (yLow - yHigh) / 2
    let corners = [CGPoint(x: x0, y: yLow), CGPoint(x: x0 + run, y: yLow), CGPoint(x: x0 + run, y: yLow - rise),
                   CGPoint(x: x0 + 2 * run, y: yLow - rise), CGPoint(x: x0 + 2 * run, y: yHigh), CGPoint(x: x1, y: yHigh)]
    var points: [CGPoint] = []
    for (a, b) in zip(corners, corners.dropFirst()) {
        let n = max(1, Int((hypot(b.x - a.x, b.y - a.y) / 6.5).rounded()))
        for i in 0..<n { let t = CGFloat(i) / CGFloat(n); points.append(CGPoint(x: a.x + (b.x - a.x) * t, y: a.y + (b.y - a.y) * t)) }
    }
    for (i, p) in points.enumerated() {
        let t = CGFloat(i) / CGFloat(max(points.count - 1, 1))
        let s = 2.4 + 1.2 * t
        ink.withAlphaComponent(0.16 + 0.62 * t).setFill()
        NSBezierPath(ovalIn: NSRect(x: p.x - s / 2, y: p.y - s / 2, width: s, height: s)).fill()
    }
    let tip = CGPoint(x: x1 + 10, y: yHigh)
    let chevron = NSBezierPath()
    chevron.move(to: CGPoint(x: tip.x - 7, y: tip.y - 7)); chevron.line(to: tip); chevron.line(to: CGPoint(x: tip.x - 7, y: tip.y + 7))
    chevron.lineWidth = 2.6; chevron.lineCapStyle = .round; chevron.lineJoinStyle = .round
    ink.withAlphaComponent(0.85).setStroke(); chevron.stroke()

    // The Taskeni logo (mark and wordmark), centred above the card.
    let logoH: CGFloat = 32, logoW = logoH * logo.size.width / logo.size.height
    logo.draw(in: NSRect(x: (W - logoW) / 2, y: 22, width: logoW, height: logoH), from: .zero, operation: .sourceOver,
              fraction: 1, respectFlipped: true, hints: [.interpolation: NSImageInterpolation.high.rawValue])

    // "Drag Taskeni to Applications" in light Geist, the name over a stroke of the mark's yellow.
    let font = geist(30, weight: 300)
    let attrs: [NSAttributedString.Key: Any] = [.font: font, .foregroundColor: ink, .kern: -0.7]
    let parts = ["Drag ", "Taskeni", " to Applications"].map { NSAttributedString(string: $0, attributes: attrs) }
    let y: CGFloat = 318
    var x = (W - parts.reduce(0) { $0 + $1.size().width }) / 2
    let name = parts[1].size()
    let marker = NSRect(x: x + parts[0].size().width - 4, y: y + name.height * 0.46, width: name.width + 8, height: name.height * 0.36)
    yellow.setFill(); NSBezierPath(roundedRect: marker, xRadius: 4, yRadius: 4).fill()
    for p in parts { p.draw(at: CGPoint(x: x, y: y)); x += p.size().width }

    // Footer, as on the site.
    let year = Calendar(identifier: .gregorian).component(.year, from: Date())
    let foot = NSAttributedString(string: "© \(year) Space Cherries LLC  ·  taskeni.app", attributes: [
        .font: geist(11, weight: 400), .foregroundColor: ink3, .kern: 0.1,
    ])
    foot.draw(at: CGPoint(x: (W - foot.size().width) / 2, y: 380))

    NSGraphicsContext.restoreGraphicsState()
    try r.representation(using: .png, properties: [:])!.write(to: outDir.appendingPathComponent(file))
}

try render(scale: 1, to: "background.png")
try render(scale: 2, to: "background@2x.png")
