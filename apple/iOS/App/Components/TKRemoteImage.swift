import SwiftUI
import TaskeniKit
import UIKit

/// A photo by address: people's and workspaces' pictures are stored as `data:` URLs, files live at
/// https addresses, and the sample workspace uses paths of the web app ("/brand/people/dana.jpg").
/// Decoded once and kept in memory, so lists don't flash or decode again while scrolling.
struct TKRemoteImage<Placeholder: View>: View {
    let src: String?
    @ViewBuilder let placeholder: Placeholder
    @State private var image: UIImage?
    @State private var loaded: String?

    var body: some View {
        ZStack {
            if let shown = image ?? TKImageStore.cached(src), loaded == nil || loaded == src {
                Color.clear.overlay { Image(uiImage: shown).resizable().scaledToFill() }.clipped()
            } else {
                placeholder
            }
        }
        .task(id: src) {
            guard let src, !src.isEmpty else { image = nil; loaded = src; return }
            let img = await TKImageStore.load(src)
            if Task.isCancelled { return }
            image = img
            loaded = src
        }
    }
}

@MainActor
enum TKImageStore {
    private static let cache: NSCache<NSString, UIImage> = {
        let c = NSCache<NSString, UIImage>()
        c.totalCostLimit = 48 * 1024 * 1024
        return c
    }()

    static func cached(_ src: String?) -> UIImage? { src.flatMap { cache.object(forKey: $0 as NSString) } }

    static func url(_ src: String) -> URL? {
        if src.hasPrefix("/") { return URL(string: src, relativeTo: AppModel.shared.server.appURL)?.absoluteURL }
        return URL(string: src)
    }

    static func load(_ src: String) async -> UIImage? {
        if let hit = cached(src) { return hit }
        let address = url(src)
        let image = await Task.detached(priority: .userInitiated) { () -> UIImage? in
            var data: Data?
            if src.hasPrefix("data:"), let comma = src.firstIndex(of: ",") {
                data = Data(base64Encoded: String(src[src.index(after: comma)...]), options: .ignoreUnknownCharacters)
            } else if let address {
                data = try? await URLSession.shared.data(from: address).0
            }
            guard let data, let img = UIImage(data: data) else { return nil }
            return await img.byPreparingForDisplay() ?? img
        }.value
        if let image { cache.setObject(image, forKey: src as NSString, cost: Int(image.size.width * image.size.height * image.scale * image.scale * 4)) }
        return image
    }
}
