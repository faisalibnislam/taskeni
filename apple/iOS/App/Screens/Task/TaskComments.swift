import SwiftUI
import TaskeniKit

/// Comments and the composer (TaskOpen.jsx, CommentComposer).
struct TaskComments: View {
    @Bindable var page: TaskPage
    let t: Doc
    let s: AppState
    @State private var editFocused = false

    private static let reactions = [("like", "thumbs-up", "Like"), ("agree", "check", "Agree"), ("great", "star", "Great"), ("seen", "eye", "Seen")]

    var body: some View {
        let people = TaskOps.people(s, board: page.board)
        let names = people.compactMap { $0.string("name").split(separator: " ").first.map(String.init) }
        let comments = (s.comments[t.id] ?? []).sorted { ($0.num("createdAt") ?? 0) < ($1.num("createdAt") ?? 0) }
        VStack(alignment: .leading, spacing: 16) {
            Text("Comments").tkFont(.label).foregroundStyle(TK.textSecondary).accessibilityAddTraits(.isHeader)
            ForEach(comments, id: \.id) { c in
                Group { if page.editingComment?.id == c.id { editor(c) } else { comment(c, names) } }
                    .modifier(TaskFlash(page: page, anchor: "c-" + c.id))
                    .id("c-" + c.id)
            }
            composer(people.filter { $0.id != s.userId }).padding(.top, comments.isEmpty ? 0 : 4)
        }
        .padding(.top, 24)
        .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
    }

    // MARK: one comment

    private func comment(_ c: Doc, _ names: [String]) -> some View {
        let u = s.users[c.string("authorId")], name = u?.string("name") ?? "Someone", mine = c.str("authorId") == s.userId
        return VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                TKAvatar(name: name, src: u?.str("avatar"), color: u?.str("color"), size: .md).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(name).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary).lineLimit(1)
                        Text(T.relTime(c.num("createdAt") ?? 0) + ((c["editedAt"] ?? .null) == .null ? "" : " · edited")).tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1)
                    }
                    pinTag(c)
                    TaskMarkdownView(text: c.string("body"), names: names, compact: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(.rect)
            .contextMenu { menu(c, mine) }
            FlowRow(spacing: 8) { ForEach(Self.reactions, id: \.0) { reaction(c, $0.0, $0.1, $0.2) } }
                .padding(.top, 8).padding(.leading, 36)
            if mine {
                HStack(spacing: 8) {
                    TKButton("Edit", variant: .subtle, size: .sm) { edit(c) }
                    TKButton("Delete", variant: .subtle, size: .sm) { page.askDeleteComment(c.id) }
                }
                .padding(.top, 2).padding(.leading, 36)
            }
        }
    }

    @ViewBuilder private func menu(_ c: Doc, _ mine: Bool) -> some View {
        Button("Copy text", systemImage: "doc.on.doc") { page.copy(c.string("body"), "Comment copied") }
        Button("Copy link to comment", systemImage: "link") { page.copy(AppModel.shared.server.appURL(path: "/b/\(t.string("boardId"))/t/\(t.id)").absoluteString + "#c-" + c.id, "Link copied") }
        Button("Quote in a reply", systemImage: "text.quote") {
            page.comment = "> " + c.string("body").replacingOccurrences(of: "\n", with: "\n> ") + "\n\n"
            page.commentCaret = (page.comment as NSString).length
            page.commentFocused = true
        }
        if mine {
            Divider()
            Button("Edit comment", systemImage: "pencil") { edit(c) }
            Button("Delete comment", systemImage: "trash", role: .destructive) { page.askDeleteComment(c.id) }
        }
    }

    private func edit(_ c: Doc) { page.editingComment = (c.id, c.string("body")); editFocused = true }

    private func editor(_ c: Doc) -> some View {
        let text = Binding { page.editingComment?.body ?? "" } set: { page.editingComment?.body = $0 }
        let save = {
            let v = text.wrappedValue.trimmingCharacters(in: .whitespacesAndNewlines)
            page.editingComment = nil
            if !v.isEmpty, v != c.string("body") { page.edit { TaskOps.editComment(&$0, t.id, c.id, v) } }
        }
        return VStack(alignment: .leading, spacing: 8) {
            TaskTextArea(placeholder: "", text: text, focused: $editFocused, accessibility: "Edit comment", onSubmit: save)
            HStack(spacing: 8) {
                TKButton("Save changes", variant: .primary, size: .sm, action: save)
                TKButton("Cancel", variant: .subtle, size: .sm) { page.editingComment = nil }
            }
        }
    }

    private func reaction(_ c: Doc, _ key: String, _ icon: String, _ label: String) -> some View {
        let who = c.doc("reactions").strings(key).compactMap { s.users[$0] }, on = who.contains { $0.id == s.userId }
        return Button { page.edit { TaskOps.toggleReaction(&$0, t.id, c.id, key) } } label: {
            HStack(spacing: 4) {
                TKIcon(icon, size: 13).foregroundStyle(TK.textSecondary)
                Text(who.isEmpty ? label : "\(label) \(who.count)").tkFont(.control(12)).foregroundStyle(TK.textPrimary)
            }
            .padding(.horizontal, 8).frame(minHeight: 26)
            .background(on ? TK.hero : TK.surfaceDefault, in: .rect(cornerRadius: 8))
            .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(on ? TK.borderDefault : TK.borderSubtle, lineWidth: 1))
        }
        .buttonStyle(.plain).tkHitSlop()
        .accessibilityValue(Text(who.map { $0.string("name") }.joined(separator: ", "))).accessibilityAddTraits(on ? .isSelected : [])
    }

    /// "Pin 2 on mockup.png" above a pinned comment.
    @ViewBuilder private func pinTag(_ c: Doc) -> some View {
        let pin = c.doc("pin")
        if !pin.isEmpty {
            let a = t.docs("attachments").first { $0.id == pin.str("attachmentId") }
            Button { if let a { page.cover = .preview(a.id) } } label: {
                HStack(spacing: 4) {
                    TKIcon("map-pin", size: 12)
                    Text("Pin \(pin.int("n") ?? 0)" + (a.map { " on " + $0.string("name") } ?? "") + (pin.bool("resolved") ? " · resolved" : "")).lineLimit(1)
                }
                .tkFont(.labelSm).foregroundStyle(TK.textSecondary).padding(.horizontal, 8).padding(.vertical, 2)
                .background(pin.bool("resolved") ? TK.surfaceMuted : TK.surfaceAccentSubtle, in: .capsule)
                .overlay(Capsule().strokeBorder(TK.borderSubtle, lineWidth: 1))
            }
            .buttonStyle(.plain).tkHitSlop().disabled(a == nil)
        }
    }

    // MARK: writing one

    private func composer(_ people: [Doc]) -> some View {
        let mention = page.commentFocused ? TaskMention.at(page.comment, caret: page.commentCaret) : nil
        let matches = mention.map { TaskMention.matches(people, $0.query) } ?? []
        return HStack(alignment: .top, spacing: 12) {
            TKAvatar(name: s.me.string("name"), src: s.me.str("avatar"), color: s.me.str("color"), size: .sm).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 8) {
                if let mention, !matches.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(matches, id: \.id) { u in
                            Button {
                                let r = mention.inserting(u, into: page.comment, caret: page.commentCaret)
                                page.commentCaret = r.caret
                                page.comment = r.text
                            } label: {
                                HStack(spacing: 8) {
                                    TKAvatar(name: u.string("name"), src: u.str("avatar"), color: u.str("color"), size: .sm)
                                    Text(u.string("name")).tkFont(.bodySm).foregroundStyle(TK.textPrimary)
                                    Spacer(minLength: 0)
                                }
                                .padding(8).frame(minHeight: 44)
                                .background(u.id == matches.first?.id ? TK.surfaceAccentSubtle : .clear, in: .rect(cornerRadius: 4)).contentShape(.rect)
                            }
                            .buttonStyle(.plain).accessibilityLabel(Text("Mention " + u.string("name")))
                        }
                    }
                    .padding(4).frame(maxWidth: 260)
                    .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
                    .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderSubtle, lineWidth: 1))
                    .tkShadow(.popover)
                }
                TaskTextArea(placeholder: "Write a comment… Markdown works: **bold**, lists, `code`, links", text: $page.comment, focused: $page.commentFocused, caret: $page.commentCaret,
                             hint: "Type @ to mention someone · paste a screenshot to attach it · ⌘↩ to post", accessibility: "Write a comment",
                             onSubmit: page.postComment, onPasteImages: paste)
                TKButton("Comment", variant: .primary, size: .sm, action: page.postComment)
                    .disabled(page.comment.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
        }
        .id("composer")
    }

    private func paste(_ images: [UIImage]) {
        for i in images { TaskUploads.shared.add(i, to: t.id, engine: page.engine, toasts: page.toasts) }
        page.toast(images.count > 1 ? "\(images.count) files attaching…" : "Attaching " + TaskUploads.screenshotName())
    }
}

/// The Activity tab: newest first.
struct TaskActivity: View {
    let page: TaskPage
    let t: Doc
    let s: AppState

    var body: some View {
        LazyVStack(alignment: .leading, spacing: 16) {
            ForEach((s.activity[t.id] ?? []).sorted { ($0.num("at") ?? 0) > ($1.num("at") ?? 0) }, id: \.id) { a in
                let u = s.users[a.string("userId")], name = u?.string("name") ?? "Someone"
                HStack(alignment: .top, spacing: 12) {
                    TKAvatar(name: name, src: u?.str("avatar"), color: u?.str("color"), size: .sm).accessibilityHidden(true)
                    Text("\(Text(name).font(TKType.bodySm.with(weight: .medium).font).foregroundStyle(TK.textPrimary)) \(a.string("text"))")
                        .tkFont(.bodySm).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    Text(T.relTime(a.num("at") ?? 0)).tkFont(.meta).foregroundStyle(TK.textTertiary).fixedSize().padding(.top, 1)
                }
                .accessibilityElement(children: .combine)
                .modifier(TaskFlash(page: page, anchor: "a-" + a.id))
                .id("a-" + a.id)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// The fade that shows which comment or change a link came for (`.tk-target`).
struct TaskFlash: ViewModifier {
    let page: TaskPage
    let anchor: String
    @State private var lit = false

    func body(content: Content) -> some View {
        content
            .background { RoundedRectangle(cornerRadius: 5).fill(TK.amber50).padding(-6).opacity(lit ? 1 : 0) }
            .onChange(of: page.focus == anchor, initial: true) { _, now in
                guard now else { return }
                lit = true
                Task {
                    try? await Task.sleep(for: .milliseconds(500))
                    withAnimation(.easeOut(duration: 1.7)) { lit = false }
                    if page.focus == anchor { page.focus = nil }
                }
            }
    }
}
