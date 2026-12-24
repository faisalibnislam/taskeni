import PhotosUI
import SwiftUI
import TaskeniKit

/// `openAvatarDialog` / `openWsAvatarDialog`: pick a photo, drag it into place, zoom, save. Saved as a
/// 192 × 192 JPEG `data:` address, like the web.
struct PictureDialog: View {
    let subject: PictureSubject
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var choosing = false
    @State private var pick: PhotosPickerItem?
    @State private var image: UIImage?
    @State private var changed = false
    @State private var zoom: CGFloat = 1
    @State private var offset: CGSize = .zero
    @State private var start: CGSize?
    @State private var pinch: CGFloat?
    @State private var error: String?
    @State private var loading = false

    var body: some View {
        TKDialog(title, description: note) {
            VStack(spacing: 16) {
                if let error { TKErrorState(title: error) }
                if let image { editor(image) } else if loading || hasPicture { ProgressView().frame(height: PictureCrop.stage) } else { empty }
            }
            .frame(maxWidth: .infinity)
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Save picture", variant: .primary, fullWidth: true, action: save)
        }
        .task {
            guard let src = current else { return }
            loading = true
            image = await TKImageStore.load(src)
            loading = false
            if image == nil { error = "Couldn't read that image" }
        }
        .photosPicker(isPresented: $choosing, selection: $pick, matching: .images)
        .onChange(of: pick) { _, item in if let item { Task { await load(item) } } }
    }

    private var doc: Doc {
        switch subject {
        case .user(let id): engine.state.users[id] ?? [:]
        case .workspace(let id): engine.state.workspaces[id] ?? [:]
        }
    }
    private var current: String? { doc.str("avatar").flatMap { $0.isEmpty ? nil : $0 } }
    private var hasPicture: Bool { current != nil && error == nil }

    private var title: String {
        switch subject {
        case .workspace: "Workspace picture"
        case .user(let id): id == engine.state.userId ? "Your profile picture" : "Profile picture for " + doc.string("name")
        }
    }
    private var note: String {
        if case .workspace = subject { return "Shown wherever \(doc.string("name")) appears." }
        return "Drag to position, zoom to fit."
    }

    private func editor(_ img: UIImage) -> some View {
        let g = PictureCrop(size: img.size, zoom: zoom, x: offset.width, y: offset.height)
        return Group {
            Color.clear
                .frame(width: PictureCrop.stage, height: PictureCrop.stage)
                .overlay { Image(uiImage: img).resizable().frame(width: g.width, height: g.height).offset(x: g.x, y: g.y) }
                .background(TK.surfaceSunken)
                .clipShape(.circle)
                .overlay(Circle().strokeBorder(TK.borderSubtle, lineWidth: 1))
                .contentShape(.circle)
                .gesture(DragGesture(minimumDistance: 1).onChanged { v in
                    let from = start ?? CGSize(width: g.x, height: g.y)
                    start = from
                    offset = CGSize(width: from.width + v.translation.width, height: from.height + v.translation.height)
                    changed = true
                }.onEnded { _ in start = nil })
                .simultaneousGesture(MagnifyGesture().onChanged { v in
                    let from = pinch ?? zoom
                    pinch = from
                    zoom = min(3, max(1, from * v.magnification))
                    changed = true
                }.onEnded { _ in pinch = nil })
                .accessibilityElement().accessibilityLabel(Text("The picture. Zoom with the slider below."))
            HStack(spacing: 12) {
                TKIcon("search", size: 15).foregroundStyle(TK.textTertiary)
                Slider(value: Binding(get: { zoom }, set: { zoom = $0; changed = true }), in: 1...3) { Text("Zoom") }.tint(TK.accent)
                Text("\(Int((zoom * 100).rounded()))%").tkFont(.labelSm).foregroundStyle(TK.textTertiary).monospacedDigit().frame(minWidth: 40, alignment: .trailing)
            }
            .frame(maxWidth: 300)
            FlowRow(spacing: 8) {
                Button { choosing = true } label: { chooserLabel("Choose another") }.buttonStyle(.plain).tkHitSlop()
                TKButton("Recenter", variant: .subtle, size: .sm) { zoom = 1; offset = .zero }
                if current != nil {
                    TKButton("Remove", icon: "trash", variant: .destructiveSubtle, size: .sm) {
                        engine.setPicture(subject, nil)
                        toasts.push(Toast(title: "Picture removed"))
                        image = nil; pick = nil; changed = false; zoom = 1; offset = .zero
                    }
                }
            }
            SettingsMeta("Drag the image to reposition it.")
        }
    }

    private func chooserLabel(_ text: String) -> some View {
        HStack(spacing: 8) { TKIcon("upload", size: 14); Text(text) }
            .tkFont(.label).foregroundStyle(TK.textPrimary)
            .padding(.horizontal, 12).frame(minHeight: 32)
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TK.borderDefault, lineWidth: 1))
    }

    private var empty: some View {
        Button { choosing = true } label: {
            VStack(spacing: 12) {
                TKAvatar(name: doc.string("name"), color: doc.str("color") ?? "orange", size: .xl)
                Text("Choose an image").tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                Text("PNG, JPEG, or WebP up to 6 MB. Cropped to a circle.").tkFont(.meta).foregroundStyle(TK.textTertiary)
            }
            .multilineTextAlignment(.center)
            .padding(.vertical, 32).padding(.horizontal, 20).frame(maxWidth: .infinity)
            .background(TK.surfaceSubtle, in: .rect(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [4, 3])))
        }
        .buttonStyle(.plain)
    }

    private func load(_ item: PhotosPickerItem) async {
        error = nil
        loading = true
        defer { loading = false }
        guard let data = try? await item.loadTransferable(type: Data.self), let img = await PictureCrop.downsample(data) else {
            error = "Couldn't read that image"
            return
        }
        image = img
        changed = true
        zoom = 1
        offset = .zero
    }

    private func save() {
        guard let image else { error = "Pick an image first"; return }
        guard changed else { dismiss(); return }
        guard let url = PictureCrop(size: image.size, zoom: zoom, x: offset.width, y: offset.height).render(image) else {
            error = "Couldn't save that crop. Try a different image."
            return
        }
        engine.setPicture(subject, url)
        toasts.push(Toast(tone: .success, title: "Picture saved"))
        dismiss()
    }
}

/// The crop's geometry (`avatarGeom`): the picture covers a 260 pt stage, zoomed 1 to 3 times, and
/// can't be dragged past its edges.
struct PictureCrop: Equatable {
    static let stage: CGFloat = 260
    static let output: CGFloat = 192
    let width: CGFloat, height: CGFloat, x: CGFloat, y: CGFloat

    init(size: CGSize, zoom: CGFloat, x: CGFloat, y: CGFloat) {
        let scale = Self.stage / max(1, min(size.width, size.height)) * zoom
        width = size.width * scale
        height = size.height * scale
        let mx = max(0, (width - Self.stage) / 2), my = max(0, (height - Self.stage) / 2)
        self.x = max(-mx, min(mx, x))
        self.y = max(-my, min(my, y))
    }

    @MainActor func render(_ image: UIImage) -> String? {
        let k = Self.output / Self.stage
        let format = UIGraphicsImageRendererFormat()
        format.scale = 1
        format.opaque = true
        let out = CGSize(width: Self.output, height: Self.output)
        let img = UIGraphicsImageRenderer(size: out, format: format).image { ctx in
            UIColor.white.setFill()
            ctx.fill(CGRect(origin: .zero, size: out))
            image.draw(in: CGRect(x: out.width / 2 + x * k - width * k / 2, y: out.height / 2 + y * k - height * k / 2, width: width * k, height: height * k))
        }
        return img.jpegData(compressionQuality: 0.82).map { "data:image/jpeg;base64," + $0.base64EncodedString() }
    }

    /// Any size of photo, brought down to 1,600 pixels for the editor, the right way up.
    static func downsample(_ data: Data) async -> UIImage? {
        await Task.detached(priority: .userInitiated) {
            guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
            let options = [kCGImageSourceCreateThumbnailFromImageAlways: true, kCGImageSourceCreateThumbnailWithTransform: true,
                           kCGImageSourceThumbnailMaxPixelSize: 1600] as CFDictionary
            return CGImageSourceCreateThumbnailAtIndex(src, 0, options).map { UIImage(cgImage: $0) }
        }.value
    }
}
