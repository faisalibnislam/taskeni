import SwiftUI
import TaskeniKit
import AppKit
import ImageIO

/// A person's photo, or their initials on their tone. A circle, as Contacts draws people.
/// Callers that only know a name (a task's assignees) still get the person's photo and colour.
struct Avatar: View {
    let name: String
    var color: String? = nil
    var image: String? = nil
    var size: CGFloat = 28
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let known = image == nil ? AppState.shared.lookPerson(named: name) : nil
        let picture = image ?? known?.avatar
        let tone = Tone.of(known?.color ?? color ?? "gray")
        ZStack {
            Circle().fill(tone.solid)
            if let picture, let ui = DataImage.decode(picture, maxSide: size * 3) {
                Image(nsImage: ui).resizable().scaledToFill().clipShape(Circle())
                    .overlay { Circle().stroke(scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.08), lineWidth: 1) }
            } else {
                // Sized to the circle, not the text size, so initials fit; never below 10 pt.
                // Small circles (22 pt and under, the stacks on cards and rows) show one initial, so
                // neighbours in a stack don't run together ("PSMR").
                let points = max(Self.minimumInitials, size * (size <= 22 ? 0.45 : 0.4))
                Text(size <= 22 ? String(Self.initials(name).prefix(1)) : Self.initials(name))
                    .font(.system(size: points, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.inkFixed)
                    .minimumScaleFactor(min(1, Self.minimumInitials / points))
                    // The avatar's label already reads the name.
                    .accessibilityHidden(true)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(name)
    }

    /// The smallest initials drawn (HIG: legible text on the Mac is 10 pt or more).
    static let minimumInitials: CGFloat = 10

    /// "Priya Raman" → "PR".
    static func initials(_ name: String) -> String {
        let s = name.split(separator: " ").prefix(2).compactMap(\.first).map(String.init).joined()
        return s.isEmpty ? "?" : s.uppercased()
    }
}

/// Up to three overlapping avatars, then "+N". One accessibility element: "Assigned to …".
struct AvatarStack: View {
    let names: [String]
    var size: CGFloat = 22
    /// The colour behind the stack, drawn as each avatar's ring so it cuts cleanly into the next.
    var ring: Color = Palette.surface

    var body: some View {
        HStack(spacing: -size * 0.2) {
            ForEach(Array(names.prefix(3).enumerated()), id: \.offset) { _, name in
                Avatar(name: name, size: size)
                    .overlay { Circle().strokeBorder(ring, lineWidth: 1.5) }
            }
            if names.count > 3 {
                Text("+\(names.count - 3)")
                    .font(.system(size: max(Avatar.minimumInitials, size * 0.42), weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.secondary)
                    .minimumScaleFactor(min(1, Avatar.minimumInitials / max(Avatar.minimumInitials, size * 0.42)))
                    .frame(width: size, height: size)
                    .background(Palette.raised, in: Circle())
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(names.isEmpty ? String(localized: "Unassigned") : String(localized: "Assigned to \(names.formatted(.list(type: .and)))"))
    }
}

/// A workspace's picture or its initial, in a rounded square (app-icon style).
struct WorkspaceTile: View {
    let name: String
    var picture: String? = nil
    var size: CGFloat = 32

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
        ZStack {
            if let picture, let ui = DataImage.decode(picture, maxSide: size * 3) {
                Image(nsImage: ui).resizable().scaledToFill()
            } else {
                Palette.accent
                Text(name.first.map { String($0).uppercased() } ?? "T")
                    .font(.system(size: max(Avatar.minimumInitials, size * 0.46), weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.onAccent)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .accessibilityHidden(true)
    }
}

/// Photos arrive as data URLs; each is decoded (and shrunk) once, then reused.
enum DataImage {
    nonisolated(unsafe) private static let cache: NSCache<NSString, NSImage> = {
        let c = NSCache<NSString, NSImage>()
        c.countLimit = 300
        c.totalCostLimit = 16 * 1024 * 1024
        return c
    }()

    static func decode(_ dataURL: String, maxSide: CGFloat = 256) -> NSImage? {
        // A short key (length and both ends), not the whole base64 string.
        let utf8 = dataURL.utf8
        let bucket = maxSide > 160 ? 512 : 160
        let key = "\(bucket):\(utf8.count):\(String(decoding: utf8.prefix(48), as: UTF8.self)):\(String(decoding: utf8.suffix(48), as: UTF8.self))" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard dataURL.hasPrefix("data:"), let comma = dataURL.firstIndex(of: ","),
              let data = Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...])),
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateThumbnailAtIndex(source, 0, [
                  kCGImageSourceCreateThumbnailFromImageAlways: true,
                  kCGImageSourceThumbnailMaxPixelSize: bucket,
                  kCGImageSourceCreateThumbnailWithTransform: true,
              ] as CFDictionary) else { return nil }
        let image = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        cache.setObject(image, forKey: key, cost: Int(image.size.width * image.size.height * 4))
        return image
    }
}
