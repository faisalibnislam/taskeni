import SwiftUI
import TaskeniKit
import UIKit

/// A person's photo, or their initials on their tone. A circle, as Contacts draws people.
/// Callers that only know a name (a task's assignees) still get the person's photo and colour.
/// It grows with Dynamic Type up to 1.6 times (`scalesWithText: false` in bars, which don't).
struct Avatar: View {
    let name: String
    var color: String? = nil
    var image: String? = nil
    var size: CGFloat = 28
    var scalesWithText = true
    @Environment(\.colorScheme) private var scheme
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let size = scalesWithText ? self.size * min(max(scale, 1), 1.6) : self.size
        let known = image == nil ? AppState.shared.lookPerson(named: name) : nil
        let picture = image ?? known?.avatar
        let tone = Tone.of(known?.color ?? color ?? "gray")
        ZStack {
            Circle().fill(tone.solid)
            if let picture, let ui = DataImage.decode(picture, maxSide: size * 3) {
                Image(uiImage: ui).resizable().scaledToFill().clipShape(Circle())
                    .overlay { Circle().stroke(scheme == .dark ? Color.white.opacity(0.12) : Color.black.opacity(0.08), lineWidth: 1) }
            } else {
                // Sized to the circle, not the text size, so initials always fit.
                Text(Self.initials(name))
                    .font(.system(size: size * 0.4, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.inkFixed)
                    .minimumScaleFactor(0.5)
            }
        }
        .frame(width: size, height: size)
        .accessibilityElement()
        .accessibilityLabel(name)
    }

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
    @ScaledMetric(relativeTo: .body) private var scale: CGFloat = 1

    var body: some View {
        let size = self.size * min(max(scale, 1), 1.6)
        HStack(spacing: -size * 0.28) {
            ForEach(Array(names.prefix(3).enumerated()), id: \.offset) { _, name in
                Avatar(name: name, size: size, scalesWithText: false)
                    .overlay { Circle().strokeBorder(Palette.surface, lineWidth: 1.5) }
            }
            if names.count > 3 {
                Text("+\(names.count - 3)")
                    .font(.system(size: size * 0.42, weight: .semibold, design: .rounded))
                    .foregroundStyle(Palette.secondary)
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
                Image(uiImage: ui).resizable().scaledToFill()
            } else {
                Palette.accent
                Text(name.first.map { String($0).uppercased() } ?? "T")
                    .font(.system(size: size * 0.46, weight: .semibold, design: .rounded))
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
    nonisolated(unsafe) private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.countLimit = 300
        c.totalCostLimit = 16 * 1024 * 1024
        return c
    }()

    static func decode(_ dataURL: String, maxSide: CGFloat = 256) -> UIImage? {
        // A short key (length and both ends), not the whole base64 string.
        let utf8 = dataURL.utf8
        let bucket = maxSide > 160 ? 512 : 160
        let key = "\(bucket):\(utf8.count):\(String(decoding: utf8.prefix(48), as: UTF8.self)):\(String(decoding: utf8.suffix(48), as: UTF8.self))" as NSString
        if let hit = cache.object(forKey: key) { return hit }
        guard dataURL.hasPrefix("data:"), let comma = dataURL.firstIndex(of: ","),
              let data = Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...])),
              var image = UIImage(data: data) else { return nil }
        let k = CGFloat(bucket) / max(image.size.width, image.size.height, 1)
        if k < 1, let small = image.preparingThumbnail(of: CGSize(width: image.size.width * k, height: image.size.height * k)) { image = small }
        cache.setObject(image, forKey: key, cost: Int(image.size.width * image.size.height * 4))
        return image
    }
}
