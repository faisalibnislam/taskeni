import AVKit
import PDFKit
import SwiftUI
import TaskeniKit

/// The full-screen file preview (DS.FilePreviewOverlay, ProofImage.jsx): images with zoom and
/// feedback pins, PDFs, video and text; anything else offers the download.
struct TaskPreview: View {
    let page: TaskPage
    @State var fileId: String
    @State private var zoom = 1.0
    @State private var sharing: TaskShared?
    @State private var busy = false
    @Environment(\.dismiss) private var dismiss

    private let ink = Color.white, soft = Color.white.opacity(0.66), line = Color.white.opacity(0.14)

    var body: some View {
        let files = page.task.map { TaskFile.all($0) } ?? []
        let i = files.firstIndex { $0.id == fileId } ?? 0
        VStack(spacing: 0) {
            if files.indices.contains(i) {
                let f = files[i]
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(f.name).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(ink).lineLimit(1).truncationMode(.middle)
                        Text(meta(f)).tkFont(.labelSm).foregroundStyle(soft).lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    TKIconButton("download", label: "Download", variant: .inverse, size: .sm) { download(f) }.disabled(busy || f.pending)
                    TKIconButton("x", label: "Close preview", variant: .inverse, size: .sm) { dismiss() }
                }
                .padding(.horizontal, 16).padding(.vertical, 12)
                stage(f)
                    .id(f.id)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Color.white.opacity(0.06), in: .rect(cornerRadius: 6))
                    .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(line, lineWidth: 1))
                    .clipShape(.rect(cornerRadius: 6))
                    .padding(.horizontal, 16)
                HStack(spacing: 16) {
                    TKIconButton("chevron-left", label: "Previous file", variant: .inverse, size: .lg) { step(-1, files) }.disabled(files.count < 2)
                    Text("\(i + 1) of \(files.count)").tkFont(.labelSm).foregroundStyle(soft).frame(minWidth: 60)
                    TKIconButton("chevron-right", label: "Next file", variant: .inverse, size: .lg) { step(1, files) }.disabled(files.count < 2)
                }
                .padding(.vertical, 12)
            } else {
                Text("This file is gone.").tkFont(.bodySm).foregroundStyle(soft).frame(maxHeight: .infinity)
                TKButton("Close") { dismiss() }.padding(24)
            }
        }
        .overlay(alignment: .bottom) { ToastStack(toasts: page.toasts).padding(.bottom, 72) }
        .background(Color(hex: 0x17181A, opacity: 0.88).ignoresSafeArea())
        .presentationBackground(.clear)
        .sheet(item: $sharing) { TaskShareSheet(url: $0.url) }
    }

    private func meta(_ f: TaskFile) -> String {
        let up = page.state.users[f.doc.string("uploaderId")]?.string("name") ?? page.state.me.string("name")
        return [f.name.split(separator: ".").last.map { $0.uppercased() } ?? "", TaskOps.fmtBytes(f.doc.num("size")), "Added by " + up].filter { !$0.isEmpty }.joined(separator: " · ")
    }

    private func step(_ by: Int, _ files: [TaskFile]) {
        guard let i = files.firstIndex(where: { $0.id == fileId }) else { return }
        zoom = 1
        fileId = files[(i + by + files.count) % files.count].id
    }

    private func download(_ f: TaskFile) {
        busy = true
        Task {
            defer { busy = false }
            do { sharing = TaskShared(url: try await TaskUploads.shared.download(f.doc)) } catch { page.fail("This file isn't available", error); dismiss() }
        }
    }

    @ViewBuilder private func stage(_ f: TaskFile) -> some View {
        let src = TaskUploads.shared.source(f.doc)
        switch f.kind {
        case "image":
            VStack(spacing: 12) {
                TaskProof(page: page, file: f, src: src, zoom: $zoom)
                FlowRow(spacing: 8) {
                    TKButton("Zoom out", size: .sm) { withAnimation(TKMotion.normal) { zoom = max(0.25, zoom - 0.25) } }
                    TKButton("Fit to screen", size: .sm) { withAnimation(TKMotion.normal) { zoom = 1 } }
                    TKButton("Zoom in", size: .sm) { withAnimation(TKMotion.normal) { zoom = min(3, zoom + 0.25) } }
                    TKButton("Download", icon: "download", size: .sm) { download(f) }.disabled(f.pending)
                }
            }
            .padding(12)
        case "pdf": TaskLoaded(src: src, name: f.name) { TaskPDF(data: $0) }.padding(12)
        case "video":
            if let src { TaskVideo(url: src).padding(12) } else { missing }
        case "text":
            TaskLoaded(src: src, name: f.name) { data in
                ScrollView {
                    Text(String(decoding: data, as: UTF8.self)).font(.system(size: 12, design: .monospaced)).foregroundStyle(TK.textPrimary).textSelection(.enabled)
                        .padding(20).frame(maxWidth: .infinity, alignment: .leading)
                }
                .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
            }
            .padding(12)
        default:
            VStack(spacing: 0) {
                Text(f.name).tkFont(.control(14)).foregroundStyle(TK.textPrimary).padding(.bottom, 8)
                Text(meta(f)).tkFont(.bodySm).foregroundStyle(TK.textSecondary).padding(.bottom, 16)
                Text("No preview for this file type. Download it to open it in its own app.").tkFont(.bodySm).foregroundStyle(TK.textSecondary).padding(.bottom, 20)
                TKButton("Download file", icon: "download", variant: .primary) { download(f) }.disabled(busy || f.pending)
            }
            .multilineTextAlignment(.center).padding(32).background(TK.surfaceDefault, in: .rect(cornerRadius: 5)).padding(16)
        }
    }

    private var missing: some View { Text("This file isn't available. The upload may not have finished.").tkFont(.bodySm).foregroundStyle(soft).padding(24) }
}

/// Loads a file's bytes, with a way to try again.
private struct TaskLoaded<Content: View>: View {
    let src: URL?
    let name: String
    @ViewBuilder let content: (Data) -> Content
    @State private var data: Data?
    @State private var failed = false
    @State private var attempt = 0

    var body: some View {
        Group {
            if let data { content(data) } else if failed {
                VStack(spacing: 12) {
                    Text("Could not read this file.").tkFont(.bodySm).foregroundStyle(.white.opacity(0.66))
                    TKButton("Try again", size: .sm) { failed = false; attempt += 1 }
                }
            } else { TaskSpinner(size: 20).foregroundStyle(.white.opacity(0.66)).accessibilityLabel(Text("Loading…")) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .task(id: attempt) {
            guard let src else { failed = true; return }
            do {
                let (d, r) = try await URLSession.shared.data(from: src)
                if let http = r as? HTTPURLResponse, http.statusCode >= 300 { failed = true } else { data = d }
            } catch { if !Task.isCancelled { failed = true } }
        }
    }
}

private struct TaskPDF: UIViewRepresentable {
    let data: Data
    func makeUIView(context: Context) -> PDFView { let v = PDFView(); v.autoScales = true; v.document = PDFDocument(data: data); return v }
    func updateUIView(_ v: PDFView, context: Context) {}
}

private struct TaskVideo: View {
    let url: URL
    @State private var player: AVPlayer?
    var body: some View { VideoPlayer(player: player).onAppear { player = AVPlayer(url: url) }.onDisappear { player?.pause() } }
}

/// An image with numbered feedback pins (ProofImage.jsx).
private struct TaskProof: View {
    let page: TaskPage
    let file: TaskFile
    let src: URL?
    @Binding var zoom: Double
    @State private var image: UIImage?
    @State private var failed = false
    @State private var attempt = 0
    @State private var placing = false
    @State private var draft: Draft?
    @State private var active: String?
    @State private var showResolved = false
    @State private var writing = false
    @GestureState private var pinch = 1.0

    private struct Draft: Equatable { var x: Double; var y: Double; var text = "" }

    var body: some View {
        let pins = TaskOps.pins(page.state, page.id, file.id)
        let resolved = pins.count { $0.doc("pin").bool("resolved") }, open = pins.count - resolved
        VStack(spacing: 12) {
            if !file.pending {
                FlowRow(spacing: 8) {
                    TKButton(placing ? "Tap the image…" : "Add pin", icon: "map-pin", variant: placing ? .primary : .secondary, size: .sm) { placing.toggle(); draft = nil }
                    if resolved > 0 { TaskCheck(label: "Show resolved (\(resolved))", checked: showResolved) { showResolved.toggle() } }
                    Text("\(open) open " + (open == 1 ? "pin" : "pins")).tkFont(.meta).foregroundStyle(.white.opacity(0.7)).frame(minHeight: 28)
                }
            }
            GeometryReader { g in
                if let image {
                    let fit = min(g.size.width / image.size.width, g.size.height / image.size.height)
                    let scale = min(3, max(0.25, zoom * pinch))
                    let w = image.size.width * fit * scale, h = image.size.height * fit * scale
                    ScrollView([.horizontal, .vertical]) {
                        Image(uiImage: image).resizable().frame(width: w, height: h).clipShape(.rect(cornerRadius: 5))
                            .accessibilityLabel(Text(file.name))
                            .overlay { overlay(pins.filter { showResolved || !$0.doc("pin").bool("resolved") }, w, h) }
                            .contentShape(.rect)
                            .onTapGesture(coordinateSpace: .local) { p in
                                guard placing else { return }
                                draft = Draft(x: p.x / w, y: p.y / h)
                                placing = false
                                writing = true
                            }
                            .frame(minWidth: g.size.width, minHeight: g.size.height)
                    }
                    .scrollBounceBehavior(.basedOnSize, axes: [.horizontal, .vertical])
                    .gesture(MagnifyGesture().updating($pinch) { v, s, _ in s = v.magnification }.onEnded { zoom = min(3, max(0.25, zoom * $0.magnification)) })
                } else if failed {
                    VStack(spacing: 12) {
                        Text("Could not read this file.").tkFont(.bodySm).foregroundStyle(.white.opacity(0.66))
                        TKButton("Try again", size: .sm) { failed = false; attempt += 1 }
                    }
                    .frame(width: g.size.width, height: g.size.height)
                } else {
                    TaskSpinner(size: 20).foregroundStyle(.white.opacity(0.66)).frame(width: g.size.width, height: g.size.height)
                }
            }
            if draft != nil { composer } else if let c = pins.first(where: { $0.id == active }) { card(c) }
        }
        .task(id: attempt) { await load() }
    }

    private func load() async {
        guard let src else { failed = true; return }
        if src.isFileURL { image = UIImage(contentsOfFile: src.path) } else { image = await TKImageStore.load(src.absoluteString) }
        if image == nil && !Task.isCancelled { failed = true }
    }

    private func overlay(_ pins: [Doc], _ w: CGFloat, _ h: CGFloat) -> some View {
        ZStack {
            ForEach(pins, id: \.id) { c in
                let p = c.doc("pin"), done = p.bool("resolved")
                Button { active = active == c.id ? nil : c.id; draft = nil } label: {
                    Text("\(p.int("n") ?? 0)").tkFont(.control(12, .semibold)).foregroundStyle(done ? TK.textSecondary : TK.textInverse)
                        .frame(width: 26, height: 26)
                        .background(done ? TK.surfaceMuted : TK.accent, in: UnevenRoundedRectangle(topLeadingRadius: 13, bottomLeadingRadius: 4, bottomTrailingRadius: 13, topTrailingRadius: 13))
                        .overlay(UnevenRoundedRectangle(topLeadingRadius: 13, bottomLeadingRadius: 4, bottomTrailingRadius: 13, topTrailingRadius: 13).strokeBorder(TK.surfaceDefault, lineWidth: 2))
                }
                .buttonStyle(.plain).tkHitSlop()
                .accessibilityLabel(Text("Pin \(p.int("n") ?? 0): \(c.string("body"))"))
                .position(x: (p.num("x") ?? 0) * w, y: (p.num("y") ?? 0) * h)
            }
            if let draft {
                Circle().fill(TK.accent).frame(width: 14, height: 14).background(Circle().fill(TK.surfaceAccentSubtle).padding(-4))
                    .position(x: draft.x * w, y: draft.y * h).allowsHitTesting(false)
            }
        }
    }

    private func panel<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 8, content: content)
            .padding(12).frame(maxWidth: 440).background(TK.surfaceDefault, in: .rect(cornerRadius: 5)).tkShadow(.popover)
    }

    private var composer: some View {
        let text = Binding { draft?.text ?? "" } set: { draft?.text = $0 }
        return panel {
            TaskTextArea(label: "Feedback on this spot", placeholder: "The button is 2px too low here", text: text, focused: $writing, rows: 2)
            HStack(spacing: 8) {
                Spacer()
                TKButton("Cancel", variant: .subtle, size: .sm) { draft = nil; writing = false }
                TKButton("Post pin", variant: .primary, size: .sm, action: post).disabled(text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
    }

    private func post() {
        guard let d = draft else { return }
        var n = 0
        page.edit { n = TaskOps.addPin(&$0, page.id, attachment: file.id, x: d.x, y: d.y, d.text.trimmingCharacters(in: .whitespacesAndNewlines)) }
        draft = nil
        writing = false
        page.toast("Pin \(n) posted", tone: .success)
    }

    private func card(_ c: Doc) -> some View {
        let p = c.doc("pin"), done = p.bool("resolved")
        return panel {
            Text("Pin \(p.int("n") ?? 0) · \(page.state.users[c.string("authorId")]?.string("name") ?? "Someone")" + (done ? " · resolved" : "")).tkFont(.meta).foregroundStyle(TK.textTertiary)
            Text(c.string("body")).tkFont(.bodySm).foregroundStyle(TK.textPrimary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Spacer()
                TKButton("Close", variant: .subtle, size: .sm) { active = nil }
                TKButton(done ? "Reopen" : "Resolve", icon: done ? "arrow-left" : "check", size: .sm) {
                    page.edit { TaskOps.resolvePin(&$0, page.id, c.id, !done) }
                    active = nil
                }
            }
        }
    }
}
