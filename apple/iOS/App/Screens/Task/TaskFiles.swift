import PhotosUI
import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

/// One attachment as the web's tile shows it: saved on the task, or still uploading.
struct TaskFile: Identifiable, Equatable {
    let doc: Doc
    var progress: Double?
    var error: String?
    var id: String { doc.id }
    var name: String { doc.string("name") }
    var kind: String { TaskOps.fileKind(name, doc.str("mime")) }
    var pending: Bool { progress != nil || error != nil }

    @MainActor static func all(_ t: Doc) -> [TaskFile] {
        let saved = t.docs("attachments")
        let ids = Set(saved.map(\.id))
        return saved.map { TaskFile(doc: $0) } + TaskUploads.shared.of(t.id).filter { !ids.contains($0.id) }.map { u in
            TaskFile(doc: ["id": .string(u.id), "name": .string(u.name), "mime": .string(u.mime), "size": .num(u.size), "uploadedAt": .number(u.at), "uploading": true],
                     progress: u.progress, error: u.error)
        }
    }

    func meta(_ s: AppState) -> String {
        let up = doc.bool("uploading") ? s.me.string("name") : s.users[doc.string("uploaderId")]?.string("name") ?? "Someone"
        let ext = name.contains(".") ? name.split(separator: ".").last.map { $0.uppercased() } ?? "" : name.uppercased()
        return [ext, TaskOps.fmtBytes(doc.num("size")), up, T.fmtShort(T.toISO(Date(timeIntervalSince1970: (doc.num("uploadedAt") ?? 0) / 1000)))].filter { !$0.isEmpty }.joined(separator: " · ")
    }
}

/// "Choose files": Photos, the camera, or Files.
struct TaskChooseFiles: View {
    let page: TaskPage
    var primary = false
    @State private var photos = false
    @State private var files = false
    @State private var picked: [PhotosPickerItem] = []

    var body: some View {
        Menu {
            Button("Photo Library", systemImage: "photo.on.rectangle") { photos = true }
            if UIImagePickerController.isSourceTypeAvailable(.camera) { Button("Take Photo", systemImage: "camera") { page.cover = .camera } }
            Button("Choose Files", systemImage: "folder") { files = true }
        } label: {
            HStack(spacing: primary ? 8 : 4) { TKIcon("upload", size: primary ? 16 : 14); Text("Choose files") }
                .tkFont(.control(primary ? 14 : 13)).padding(.horizontal, primary ? 16 : 12).frame(minHeight: primary ? 36 : 28)
                .foregroundStyle(primary ? TK.textInverse : TK.textPrimary)
                .background(primary ? TK.accent : TK.surfaceDefault, in: .rect(cornerRadius: primary ? 5 : 4))
                .overlay(RoundedRectangle(cornerRadius: primary ? 5 : 4).strokeBorder(primary ? .clear : TK.borderDefault, lineWidth: 1))
                .tkShadow(.xs)
        }
        .buttonStyle(.plain).tkHitSlop()
        .photosPicker(isPresented: $photos, selection: $picked, maxSelectionCount: 20, matching: .any(of: [.images, .videos]), preferredItemEncoding: .compatible)
        .fileImporter(isPresented: $files, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            switch result {
            case .success(let urls): urls.forEach(take)
            case .failure(let error): page.fail("Couldn’t open the file", error)
            }
        }
        .onChange(of: picked) { _, items in
            guard !items.isEmpty else { return }
            picked = []
            Task { for (i, it) in items.enumerated() { await take(it, i, of: items.count) } }
        }
    }

    /// Copies a file from the Files app while we may read it.
    private func take(_ url: URL) {
        let scoped = url.startAccessingSecurityScopedResource()
        defer { if scoped { url.stopAccessingSecurityScopedResource() } }
        do {
            let to = try TaskUploads.scratch(url.lastPathComponent)
            try FileManager.default.copyItem(at: url, to: to)
            TaskUploads.shared.add(to, to: page.id, engine: page.engine, toasts: page.toasts)
        } catch { page.fail("Couldn’t open " + url.lastPathComponent, error) }
    }

    private func take(_ item: PhotosPickerItem, _ i: Int, of n: Int) async {
        do {
            guard let file = try await item.loadTransferable(type: TaskPickedFile.self) else { throw TaskUploads.Failed("Photos didn’t hand over this item. Try again.") }
            TaskUploads.shared.add(file.url, to: page.id, engine: page.engine, toasts: page.toasts)
        } catch { page.fail("Couldn’t attach the photo", error) }
    }
}

/// A photo or video from the library, copied into the app's folder as a file.
private struct TaskPickedFile: Transferable {
    let url: URL
    static var transferRepresentation: some TransferRepresentation {
        FileRepresentation(importedContentType: .item) { got in
            let to = try TaskUploads.scratch(got.file.lastPathComponent)
            try FileManager.default.copyItem(at: got.file, to: to)
            return TaskPickedFile(url: to)
        }
    }
}

/// The Attachments section of Overview (`full`), or the Files tab's list.
struct TaskFiles: View {
    let page: TaskPage
    let t: Doc
    let s: AppState
    var full = true
    @State private var over = false

    var body: some View {
        let files = TaskFile.all(t)
        if full {
            TaskSection("Attachments", note: files.isEmpty ? "" : "\(files.count) file" + (files.count == 1 ? "" : "s")) {
                VStack(alignment: .leading, spacing: 12) {
                    TaskDashed(text: "Drop files here, or choose them from your computer. Images, PDFs, video, and text files get a preview.", centered: true)
                        .background(over ? TK.surfaceAccentSubtle : .clear, in: .rect(cornerRadius: 5))
                        .onDrop(of: [.item], isTargeted: $over, perform: drop)
                    VStack(alignment: .leading, spacing: 8) { ForEach(files) { f in VStack(alignment: .leading, spacing: 0) { TaskFileTile(page: page, t: t, s: s, file: f); extras(f) } } }
                }
            } trailing: { TaskChooseFiles(page: page) }
        } else if files.isEmpty {
            VStack(spacing: 16) {
                TKEmptyState(icon: "paperclip", title: "No files yet", description: "Drop a file on the Overview tab, or choose one from your computer.").padding(.bottom, -36)
                TaskChooseFiles(page: page, primary: true)
            }
            .padding(.bottom, 36)
        } else {
            VStack(alignment: .leading, spacing: 8) { ForEach(files) { TaskFileTile(page: page, t: t, s: s, file: $0) } }
        }
    }

    @ViewBuilder private func extras(_ f: TaskFile) -> some View {
        let isCover = t.str("coverAttachmentId") == f.id
        FlowRow(spacing: 8) {
            if f.kind == "image", !f.pending {
                TKButton(isCover ? "Remove as cover" : "Use as card cover", icon: "eye", variant: .subtle, size: .sm) { TaskFileTile.cover(page, t, f) }
            }
            if let e = f.error {
                Text(e).tkFont(.meta).foregroundStyle(TK.textDanger)
                TKButton("Retry upload", icon: "loader-circle", size: .sm) { TaskUploads.shared.retry(f.id, engine: page.engine, toasts: page.toasts) }
            }
            if !TaskOps.isPreviewable(f.kind) { Text("No preview for this format. Download to open it.").tkFont(.meta).foregroundStyle(TK.textTertiary) }
        }
        .padding(.top, 8).padding(.bottom, 2).padding(.leading, 2)
    }

    /// Files dragged from another app on iPad.
    private func drop(_ providers: [NSItemProvider]) -> Bool {
        for p in providers {
            let type = p.registeredTypeIdentifiers.first ?? UTType.item.identifier
            _ = p.loadFileRepresentation(forTypeIdentifier: type) { url, error in
                let copy = url.flatMap { u -> URL? in
                    guard let to = try? TaskUploads.scratch(u.lastPathComponent), (try? FileManager.default.copyItem(at: u, to: to)) != nil else { return nil }
                    return to
                }
                Task { @MainActor in
                    if let copy { TaskUploads.shared.add(copy, to: page.id, engine: page.engine, toasts: page.toasts) } else {
                        page.toast("Couldn’t attach the file", error?.localizedDescription ?? "Try choosing it instead.", tone: .error)
                    }
                }
            }
        }
        return !providers.isEmpty
    }
}

/// `DS.AttachmentTile`.
struct TaskFileTile: View {
    let page: TaskPage
    let t: Doc
    let s: AppState
    let file: TaskFile
    @State private var sharing: TaskShared?
    @State private var busy = false

    var body: some View {
        let (icon, tint, fg): (String, Color, Color) = switch file.kind {
        case "image": ("eye", TK.surfaceInfoSubtle, TK.textInfo)
        case "design": ("layout-grid", TK.surfaceInfoSubtle, TK.textInfo)
        case "pdf": ("folder", TK.red50, TK.textDanger)
        case "office": ("table-2", TK.leaf50, TK.leaf700)
        case "video", "text": ("folder", TK.sage150, TK.textSecondary)
        default: ("link", TK.melon50, TK.melon700)
        }
        HStack(spacing: 12) {
            Button(action: open) {
                HStack(spacing: 12) {
                    TKIcon(icon, size: 17).foregroundStyle(fg).frame(width: 38, height: 38).background(tint, in: .rect(cornerRadius: 4))
                    VStack(alignment: .leading, spacing: 0) {
                        Text(file.name).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary).lineLimit(1).truncationMode(.middle)
                        if let p = file.progress { TKProgressBar(value: p, height: 3, label: "Uploading \(file.name)").padding(.top, 4) } else {
                            Text(file.meta(s)).tkFont(.labelSm).foregroundStyle(TK.textTertiary).lineLimit(1)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(file.name)).accessibilityValue(Text(file.progress.map { "Uploading, \(Int($0))%" } ?? file.meta(s)))
            if file.progress == nil {
                HStack(spacing: 2) {
                    if file.error == nil {
                        if busy { TaskSpinner(size: 14).foregroundStyle(TK.textTertiary).frame(width: 28, height: 28) } else {
                            TKIconButton("download", label: "Download", size: .sm, action: download)
                        }
                    }
                    TKIconButton("trash", label: "Remove", variant: .destructive, size: .sm, action: remove)
                }
            }
        }
        .padding(8)
        .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
        .contextMenu {
            Button("Open preview", systemImage: "arrow.up.left.and.arrow.down.right", action: open).disabled(!TaskOps.isPreviewable(file.kind) || file.progress != nil)
            Button("Download", systemImage: "arrow.down.circle", action: download).disabled(file.pending)
            if file.kind == "image", !file.pending {
                Button(t.str("coverAttachmentId") == file.id ? "Remove as cover" : "Use as card cover", systemImage: "square.grid.2x2") { Self.cover(page, t, file) }
            }
            if file.error != nil { Button("Try again", systemImage: "arrow.clockwise") { TaskUploads.shared.retry(file.id, engine: page.engine, toasts: page.toasts) } }
            Button("Copy file name", systemImage: "doc.on.doc") { page.copy(file.name, "Copied") }
            Divider()
            Button("Remove", systemImage: "trash", role: .destructive, action: remove)
        }
        .sheet(item: $sharing) { TaskShareSheet(url: $0.url) }
    }

    static func cover(_ page: TaskPage, _ t: Doc, _ f: TaskFile) {
        page.edit { TaskOps.patch(&$0, t.id, ["coverAttachmentId": t.str("coverAttachmentId") == f.id ? .null : .string(f.id)]) }
    }

    private func open() { page.cover = .preview(file.id) }

    private func download() {
        busy = true
        Task {
            defer { busy = false }
            do { sharing = TaskShared(url: try await TaskUploads.shared.download(file.doc)) } catch { page.fail("This file isn't available", error) }
        }
    }

    private func remove() {
        TaskUploads.shared.remove(file.id)
        if t.docs("attachments").contains(where: { $0.id == file.id }) {
            page.edit { s in
                guard let now = s.tasks[t.id] else { return }
                var f: Doc = ["attachments": .docs(now.docs("attachments").filter { $0.id != file.id })]
                if now.str("coverAttachmentId") == file.id { f["coverAttachmentId"] = .null }
                TaskOps.patch(&s, t.id, f, log: "removed " + file.name)
            }
        }
        page.toast("Attachment removed")
    }
}

struct TaskShared: Identifiable { let url: URL; var id: String { url.path } }

/// The system share sheet: save to Files or Photos, AirDrop, or open in another app.
struct TaskShareSheet: UIViewControllerRepresentable {
    let url: URL
    func makeUIViewController(context: Context) -> UIActivityViewController { UIActivityViewController(activityItems: [url], applicationActivities: nil) }
    func updateUIViewController(_ v: UIActivityViewController, context: Context) {}
}

/// The camera, for a photo to attach.
struct TaskCamera: UIViewControllerRepresentable {
    let take: (UIImage) -> Void
    @Environment(\.dismiss) private var dismiss

    func makeCoordinator() -> Coordinator { Coordinator(self) }
    func makeUIViewController(context: Context) -> UIImagePickerController {
        let c = UIImagePickerController()
        c.sourceType = .camera
        c.delegate = context.coordinator
        return c
    }
    func updateUIViewController(_ v: UIImagePickerController, context: Context) {}

    final class Coordinator: NSObject, UIImagePickerControllerDelegate, UINavigationControllerDelegate {
        let parent: TaskCamera
        init(_ parent: TaskCamera) { self.parent = parent }
        func imagePickerController(_ p: UIImagePickerController, didFinishPickingMediaWithInfo info: [UIImagePickerController.InfoKey: Any]) {
            if let image = info[.originalImage] as? UIImage { parent.take(image) }
            parent.dismiss()
        }
        func imagePickerControllerDidCancel(_ p: UIImagePickerController) { parent.dismiss() }
    }
}
