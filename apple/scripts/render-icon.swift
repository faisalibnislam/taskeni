// Renders the 1024×1024 macOS app icon master from the Taskeni mark (same artwork as
// public/icons/icon.svg / icon-512.png), laid out on Apple's macOS icon grid: an 824-pt rounded
// square centred on a transparent 1024 canvas, so the Dock shows it at the same size as other apps.
//
// With --ios it renders the iOS variant instead: full-bleed and opaque (iOS applies its own mask).
//
//   swift scripts/render-icon.swift <out.png> [--ios]
import AppKit

let args = Array(CommandLine.arguments.dropFirst())
let out = args.first { !$0.hasPrefix("--") } ?? "icon-1024.png"
let ios = args.contains("--ios")
let size = 1024
let inset: CGFloat = ios ? 0 : 100
let square: CGFloat = ios ? 1024 : 824
let radius: CGFloat = ios ? 0 : 185.4

guard let ctx = CGContext(data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: 0,
                          space: CGColorSpace(name: CGColorSpace.sRGB)!, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)
else { fatalError("no context") }

// SVG space (y down) → CG space (y up).
ctx.translateBy(x: 0, y: CGFloat(size))
ctx.scaleBy(x: 1, y: -1)

// Soft drop shadow under the tile.
ctx.saveGState()
if !ios { ctx.setShadow(offset: CGSize(width: 0, height: 10), blur: 24, color: CGColor(gray: 0, alpha: 0.28)) }
let tileRect = CGRect(x: inset, y: inset, width: square, height: square)
let tile = radius > 0 ? CGPath(roundedRect: tileRect, cornerWidth: radius, cornerHeight: radius, transform: nil) : CGPath(rect: tileRect, transform: nil)
ctx.addPath(tile)
ctx.setFillColor(CGColor(srgbRed: 0xF8 / 255, green: 0xE7 / 255, blue: 0x7F / 255, alpha: 1))
ctx.fillPath()
ctx.restoreGState()

// The mark: a staircase polygon from public/icons/icon.svg (512 space).
let points: [(CGFloat, CGFloat)] = [
    (413.283, 179.548), (342.987, 179.548), (342.987, 287.336), (235.199, 287.336), (235.199, 395.123),
    (101.051, 395.123), (101.051, 331.271), (171.347, 331.271), (171.347, 223.483), (279.134, 223.483),
    (279.134, 115.696), (413.283, 115.696),
]
let scale = square / 512
let path = CGMutablePath()
for (i, p) in points.enumerated() {
    let pt = CGPoint(x: inset + p.0 * scale, y: inset + p.1 * scale)
    if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
}
path.closeSubpath()
ctx.addPath(path)
ctx.setFillColor(CGColor(srgbRed: 0x1B / 255, green: 0x1A / 255, blue: 0x14 / 255, alpha: 1))
ctx.fillPath()

guard var image = ctx.makeImage() else { fatalError("no image") }
if ios, let opaque = image.copy(colorSpace: CGColorSpace(name: CGColorSpace.sRGB)!) { image = opaque } // iOS icons can't have alpha

let rep = NSBitmapImageRep(cgImage: image)
guard let png = rep.representation(using: .png, properties: [:]) else { fatalError("no png") }
try png.write(to: URL(fileURLWithPath: out))
print("wrote \(out)")
