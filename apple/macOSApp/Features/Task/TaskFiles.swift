import AppKit
import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

// Files: add (picker, drag and drop, paste), Quick Look (Space on the selected file), drag out to
// Finder or Mail, download, card cover, remove, retry; feedback pins on images.

struct TaskFilesSection: View {
    @Bindable var store: TaskStore
    let task: TaskDoc
    @State private var picking = false
    @State private var opening: String?
    /// The selected file (a click selects it; Space shows it in Quick Look, ↑↓ move).
    @FocusState private var selected: String?

    private var engine: TaskEngine { .shared }

    var body: some View {
        let files = task.attachments
        let uploads = engine.uploads[task.id] ?? []
        Section {
            ForEach(uploads) { u in uploadRow(u) }
            ForEach(files) { a in row(a) }
            if files.isEmpty && uploads.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Drop files here, paste a screenshot, or choose them from your Mac. Images, PDFs, video and text get a preview.")
                        .font(.callout)
                        .foregroundStyle(Palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                    if store.canEdit {
                        Button { picking = true } label: { Label("Choose Files…", lucide: "upload") }.controlSize(.small)
                    }
                }
                .padding(.vertical, 2)
            }
        } header: {
            HStack {
                Text(files.isEmpty ? String(localized: "Files") : String(localized: "Files (\(files.count))"))
                Spacer()
                if store.canEdit {
                    Button { picking = true } label: { Label("Add Files", lucide: "paperclip") }
                        .buttonStyle(.borderless)
                        .controlSize(.small)
                        .help("Add Files (or drop them on the task)")
                        .accessibilityIdentifier("task.addFiles")
                }
            }
        }
        .fileImporter(isPresented: $picking, allowedContentTypes: [.item], allowsMultipleSelection: true) { result in
            if case .success(let urls) = result, !urls.isEmpty { engine.upload(task, files: urls) }
        }
    }

    private func uploadRow(_ u: TaskEngine.Upload) -> some View {
        HStack(spacing: 10) {
            FileThumb(url: nil, kind: FileKind.of(name: u.name, mime: nil))
            VStack(alignment: .leading, spacing: 2) {
                Text(u.name).lineLimit(1)
                if let e = u.error {
                    Text(e).font(.subheadline).foregroundStyle(Palette.danger)
                } else {
                    Text("Uploading…").font(.subheadline).foregroundStyle(Palette.secondary)
                }
            }
            Spacer()
            if u.error != nil {
                Button("Retry") { engine.retryUpload(task, u.id) }.controlSize(.small)
                Button { engine.dismissUpload(task.id, u.id) } label: { Icon("x", size: 12) }.buttonStyle(.borderless).help("Dismiss")
            } else {
                ProgressView().controlSize(.small)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func row(_ a: TaskAttachment) -> some View {
        let pins = engine.comments(of: task.id).filter { $0.pin?.attachmentId == a.id }
        let open = pins.filter { $0.pin?.resolved == false }.count
        let isCover = task.coverAttachmentId == a.id
        return HStack(spacing: 10) {
            FileThumb(url: a.kind == .image ? a.url : nil, kind: a.kind)
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 6) {
                    Text(a.name).lineLimit(1).truncationMode(.middle)
                    if isCover { LabelChip(name: String(localized: "Cover"), tone: "gray") }
                }
                Text(meta(a)).font(.subheadline).foregroundStyle(Palette.secondary).lineLimit(1)
                if open > 0 {
                    Text(open == 1 ? String(localized: "1 open pin") : String(localized: "\(open) open pins")).font(.subheadline).foregroundStyle(Palette.highlight)
                }
            }
            Spacer(minLength: 4)
            if opening == a.id { ProgressView().controlSize(.small) }
            if a.kind == .image {
                Button { store.proof = a } label: { Icon("map-pin", size: 14) }
                    .buttonStyle(.borderless)
                    .help("Feedback Pins")
                    .accessibilityLabel(String(localized: "Feedback pins on \(a.name)"))
            }
            Menu {
                menu(a)
            } label: {
                Image(lucide: "ellipsis", size: 14)
            }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .menuIndicator(.hidden)
            .fixedSize()
            .accessibilityLabel(String(localized: "\(a.name) options"))
        }
        .rowHighlight(selected: selected == a.id)
        .contentShape(Rectangle())
        .focusable()
        .focusEffectDisabled()
        .focused($selected, equals: a.id)
        .onTapGesture(count: 2) { quickLook(a) }
        .simultaneousGesture(TapGesture().onEnded { selected = a.id })
        .onKeyPress(.space) {
            quickLook(a)
            return .handled
        }
        .onMoveCommand { direction in
            let ids = task.attachments.map(\.id)
            guard let i = ids.firstIndex(of: a.id) else { return }
            switch direction {
            case .up where i > 0: selected = ids[i - 1]
            case .down where i + 1 < ids.count: selected = ids[i + 1]
            default: break
            }
        }
        // Drag the file itself to Finder, Mail or another app: it downloads when it's dropped.
        .onDrag { TaskFileDrag.provider(a) }
        .contextMenu { menu(a) }
        .accessibilityElement(children: .combine)
        .accessibilityAction(named: Text("Quick Look")) { quickLook(a) }
        .accessibilityIdentifier("task.file.\(a.name)")
    }

    @ViewBuilder
    private func menu(_ a: TaskAttachment) -> some View {
        Button { quickLook(a) } label: { Label("Quick Look", lucide: "eye") }
        if a.kind == .image {
            Button { store.proof = a } label: { Label("Feedback Pins…", lucide: "map-pin") }
        }
        Button { download(a) } label: { Label("Download…", lucide: "download") }
        if a.kind == .image, store.canEdit {
            Button { engine.toggleCover(task, a) } label: {
                Label(task.coverAttachmentId == a.id ? String(localized: "Remove as Card Cover") : String(localized: "Use as Card Cover"), lucide: "layout-grid")
            }
        }
        Button {
            Clipboard.copy(a.name)
            AppState.shared.toast = ToastMessage(text: String(localized: "Copied"), icon: "copy")
        } label: { Label("Copy File Name", lucide: "copy") }
        if store.canEdit {
            Divider()
            Button(role: .destructive) { engine.removeAttachment(task, a) } label: { Label("Remove", lucide: "trash") }
        }
    }

    private func meta(_ a: TaskAttachment) -> String {
        [a.ext.isEmpty ? nil : a.ext, a.size.map(\.fileSize), a.uploaderId.map(engine.name), a.uploadedAt.map { DueText.short(DueText.local(Date(ms: $0))) }]
            .compactMap { $0 }.joined(separator: " · ")
    }

    private func quickLook(_ a: TaskAttachment) {
        opening = a.id
        Task {
            defer { opening = nil }
            if let local = await TaskFileCache.local(a) { store.preview = local }
            else { AppState.shared.toast = ToastMessage(text: String(localized: "Couldn't open \(a.name). Check your connection and try again."), isError: true) }
        }
    }

    private func download(_ a: TaskAttachment) {
        Task {
            guard let local = await TaskFileCache.local(a) else {
                AppState.shared.toast = ToastMessage(text: String(localized: "This file isn't available. The upload may not have finished."), isError: true)
                return
            }
            let panel = NSSavePanel()
            panel.nameFieldStringValue = a.name
            panel.canCreateDirectories = true
            guard panel.runModal() == .OK, let dest = panel.url else { return }
            try? FileManager.default.removeItem(at: dest)
            do {
                try FileManager.default.copyItem(at: local, to: dest)
                AppState.shared.toast = ToastMessage(text: String(localized: "Saved \(dest.lastPathComponent)"), icon: "download")
            } catch {
                AppState.shared.toast = ToastMessage(text: errorText(error), isError: true)
            }
        }
    }
}

/// An attachment dragged out of the task: a file the receiving app gets once it's downloaded.
enum TaskFileDrag {
    @MainActor
    static func provider(_ a: TaskAttachment) -> NSItemProvider {
        let provider = NSItemProvider()
        provider.suggestedName = a.name
        let type = a.mime.flatMap { UTType(mimeType: $0) } ?? UTType(filenameExtension: a.ext) ?? .data
        provider.registerFileRepresentation(forTypeIdentifier: type.identifier, fileOptions: [], visibility: .all) { done in
            Task { @MainActor in
                if let url = await TaskFileCache.local(a) { done(url, false, nil) } else { done(nil, false, CocoaError(.fileReadUnknown)) }
            }
            return nil
        }
        return provider
    }
}

/// Files downloaded once under their own names (for Quick Look, Save and dragging out).
@MainActor
enum TaskFileCache {
    static func local(_ a: TaskAttachment) async -> URL? {
        guard let url = a.url else { return nil }
        if url.isFileURL { return url }
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("TaskeniFiles/\(a.id)", isDirectory: true)
        let safe = a.name.replacingOccurrences(of: "/", with: "-")
        let dest = dir.appendingPathComponent(safe.isEmpty ? "file" : safe)
        if FileManager.default.fileExists(atPath: dest.path) { return dest }
        do {
            let (tmp, _) = try await URLSession.shared.download(from: url)
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
            try FileManager.default.moveItem(at: tmp, to: dest)
            return dest
        } catch {
            return nil
        }
    }
}

/// A file's thumbnail: the image itself, or its kind's icon.
struct FileThumb: View {
    let url: URL?
    let kind: FileKind
    var size: CGFloat = 36

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        ZStack {
            shape.fill(Palette.raised)
            if let url {
                AsyncImage(url: url) { phase in
                    if let image = phase.image { image.resizable().scaledToFill() } else { Icon(kind.icon, size: 16).foregroundStyle(Palette.secondary) }
                }
            } else {
                Icon(kind.icon, size: 16).foregroundStyle(Palette.secondary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(shape)
        .overlay { shape.strokeBorder(Palette.separator, lineWidth: 0.5) }
        .accessibilityHidden(true)
    }
}

// MARK: - Feedback pins

/// Feedback pins on an image (src/app-view/features/task/ProofImage.jsx): Add Pin, click the
/// image, write the comment; numbered pins, resolve or reopen, Show Resolved.
struct TaskProofSheet: View {
    let task: TaskDoc
    let attachment: TaskAttachment
    let store: TaskStore
    @Environment(\.dismiss) private var dismiss
    @State private var image: NSImage?
    @State private var failed = false
    @State private var adding = false
    @State private var draft: CGPoint?
    @State private var text = ""
    @State private var active: String?
    @State private var showResolved = false
    @FocusState private var focused: Bool

    private var engine: TaskEngine { .shared }

    var body: some View {
        let pins = engine.comments(of: task.id).filter { $0.pin?.attachmentId == attachment.id }.sorted { ($0.pin?.n ?? 0) < ($1.pin?.n ?? 0) }
        let visible = pins.filter { showResolved || $0.pin?.resolved == false }
        let resolvedCount = pins.filter { $0.pin?.resolved == true }.count
        VStack(spacing: 12) {
            HStack(spacing: 12) {
                Text(attachment.name).font(.dialogTitle).lineLimit(1).accessibilityAddTraits(.isHeader)
                Spacer()
                Text(pins.count - resolvedCount == 1 ? String(localized: "1 open pin") : String(localized: "\(pins.count - resolvedCount) open pins"))
                    .font(.callout).foregroundStyle(Palette.secondary)
                if resolvedCount > 0 {
                    Toggle(String(localized: "Show Resolved (\(resolvedCount))"), isOn: $showResolved).toggleStyle(.checkbox)
                }
                Toggle(isOn: $adding) { Label(adding ? String(localized: "Click the Image…") : String(localized: "Add Pin"), lucide: "map-pin") }
                    .toggleStyle(.button)
                    .disabled(!store.canEdit)
                    .accessibilityIdentifier("proof.addPin")
            }
            GeometryReader { geo in
                ZStack {
                    if let image {
                        let fit = fitted(image.size, in: geo.size)
                        ZStack(alignment: .topLeading) {
                            Image(nsImage: image).resizable().frame(width: fit.width, height: fit.height)
                                .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .contentShape(Rectangle())
                                .onTapGesture(coordinateSpace: .local) { p in
                                    guard adding else { active = nil; return }
                                    draft = CGPoint(x: p.x / fit.width, y: p.y / fit.height)
                                    adding = false
                                    text = ""
                                    focused = true
                                }
                            ForEach(visible) { c in marker(c, fit: fit) }
                            if let d = draft {
                                Circle().fill(Palette.highlight).frame(width: 14, height: 14)
                                    .overlay(Circle().stroke(Palette.surface, lineWidth: 2))
                                    .position(x: d.x * fit.width, y: d.y * fit.height)
                            }
                        }
                        .frame(width: fit.width, height: fit.height)
                    } else if failed {
                        EmptyState(String(localized: "Couldn't Load the Image"), icon: "image")
                    } else {
                        ProgressView()
                    }
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            .frame(minHeight: 380)
            if let d = draft {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Feedback on this spot").font(.dialogHeading)
                    TextField("The button is 2px too low here", text: $text, axis: .vertical)
                        .textFieldStyle(.roundedBorder)
                        .lineLimit(2...4)
                        .focused($focused)
                    HStack {
                        Spacer()
                        Button("Cancel") { draft = nil }
                        Button("Post Pin") {
                            let n = (pins.compactMap { $0.pin?.n }.max() ?? 0) + 1
                            engine.addComment(engine.task(task.id) ?? task, body: text,
                                              pin: TaskComment.Pin(attachmentId: attachment.id, x: d.x, y: d.y, n: n, resolved: false))
                            draft = nil
                        }
                        .buttonStyle(.prominent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                .padding(12)
                .background(Palette.raised, in: RoundedRectangle(cornerRadius: DialogMetrics.cardRadius, style: .continuous))
            } else if let c = visible.first(where: { $0.id == active }), let pin = c.pin {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Pin \(pin.n) · \(engine.name(c.authorId))" + (pin.resolved ? String(localized: " · resolved") : ""))
                        .font(.subheadline).foregroundStyle(Palette.secondary)
                    MarkdownText(c.body)
                    HStack {
                        Spacer()
                        Button("Close") { active = nil }
                        Button { engine.setPinResolved(c, !pin.resolved); active = nil } label: {
                            Label(pin.resolved ? String(localized: "Reopen") : String(localized: "Resolve"), lucide: pin.resolved ? "rotate-ccw" : "check")
                        }
                        .disabled(!store.canEdit)
                    }
                }
                .padding(12)
                .background(Palette.raised, in: RoundedRectangle(cornerRadius: DialogMetrics.cardRadius, style: .continuous))
            }
            HStack {
                Text("Pins stay where you put them. Each one is a comment on the task.").font(.subheadline).foregroundStyle(Palette.secondary)
                Spacer()
                Button("Done") { dismiss() }.keyboardShortcut(.cancelAction)
            }
        }
        .padding(20)
        .frame(minWidth: 720, idealWidth: 860, minHeight: 600, idealHeight: 700)
        .task {
            if let url = await TaskFileCache.local(attachment), let img = NSImage(contentsOf: url) { image = img } else { failed = true }
        }
        .accessibilityIdentifier("task.proof")
    }

    private func marker(_ c: TaskComment, fit: CGSize) -> some View {
        let pin = c.pin!
        return Button { active = active == c.id ? nil : c.id } label: {
            Text("\(pin.n)")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(pin.resolved ? Palette.secondary : Palette.onAccent)
                .frame(width: 24, height: 24)
                .background(pin.resolved ? Palette.raised : Palette.accent, in: UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 3, bottomTrailingRadius: 12, topTrailingRadius: 12))
                .overlay(UnevenRoundedRectangle(topLeadingRadius: 12, bottomLeadingRadius: 3, bottomTrailingRadius: 12, topTrailingRadius: 12).stroke(Palette.surface, lineWidth: 2))
                .shadow(color: .black.opacity(0.18), radius: 3, y: 1)
        }
        .buttonStyle(.plain)
        .position(x: pin.x * fit.width, y: pin.y * fit.height)
        .accessibilityLabel(String(localized: "Pin \(pin.n): \(c.body)"))
    }

    private func fitted(_ size: CGSize, in box: CGSize) -> CGSize {
        guard size.width > 0, size.height > 0 else { return box }
        let s = min(box.width / size.width, box.height / size.height, 1.5)
        return CGSize(width: size.width * s, height: size.height * s)
    }
}
