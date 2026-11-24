import AppKit
import SwiftUI
import TaskeniKit

// The conversation: comments (reactions, edit, delete, quote, copy link), the comment box with
// @mentions, history, Keni AI, where the task shows and its pull requests.

// MARK: - Comments

struct TaskCommentsSection: View {
    @Bindable var store: TaskStore
    let task: TaskDoc

    var body: some View {
        let comments = TaskEngine.shared.comments(of: task.id)
        Section {
            if comments.isEmpty {
                Text("No comments yet. Mention someone with @ and their first name.")
                    .foregroundStyle(Palette.secondary)
            }
            ForEach(comments) { c in
                TaskCommentRow(store: store, task: task, comment: c)
                    .id("c-\(c.id)")
                    .listRowBackground(store.flash == "c-\(c.id)" ? Palette.highlightFill : nil)
            }
        } header: {
            Text(comments.isEmpty ? String(localized: "Comments") : String(localized: "Comments (\(comments.count))"))
        }
        .accessibilityIdentifier("task.comments")
    }
}

private struct TaskCommentRow: View {
    @Bindable var store: TaskStore
    let task: TaskDoc
    let comment: TaskComment
    @State private var editing = false
    @State private var draft = ""
    @State private var confirmDelete = false
    @State private var hovering = false
    /// ⌘↩ saves the edit only while its editor has focus; elsewhere it's Task › Mark as Done.
    @FocusState private var editFocused: Bool

    private var engine: TaskEngine { .shared }
    private var mine: Bool { comment.authorId == engine.me }

    var body: some View {
        let who = engine.person(comment.authorId)
        HStack(alignment: .top, spacing: 10) {
            Avatar(name: who.name, color: who.color, image: who.avatar, size: 26)
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Text(mine ? String(localized: "You") : who.name).font(.subheadline.weight(.semibold))
                    Text(RelTime.text(comment.createdAt)).font(.subheadline).foregroundStyle(Palette.secondary)
                        .help(Date(ms: comment.createdAt).formatted(date: .abbreviated, time: .shortened))
                    if comment.editedAt != nil { Text("· edited").font(.subheadline).foregroundStyle(Palette.secondary) }
                    if comment.pending { ProgressView().controlSize(.mini).accessibilityLabel("Sending") }
                    Spacer(minLength: 4)
                    if hovering && !editing {
                        Menu { menu } label: { Image(lucide: "ellipsis", size: 13).iconHitArea() }
                            .menuStyle(.button)
                            .buttonStyle(.borderless)
                            .menuIndicator(.hidden)
                            .fixedSize()
                            .accessibilityLabel("Comment options")
                    }
                }
                if let pin = comment.pin {
                    let file = task.attachments.first { $0.id == pin.attachmentId }
                    Button { if let file { store.proof = file } } label: {
                        Label(String(localized: "Pin \(pin.n)") + (file.map { String(localized: " on \($0.name)") } ?? "") + (pin.resolved ? String(localized: " · resolved") : ""),
                              lucide: "map-pin")
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Palette.secondary)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 2)
                            .background(pin.resolved ? Palette.raised : Palette.highlightFill, in: Capsule())
                    }
                    .buttonStyle(.plain)
                    .disabled(file == nil)
                }
                if editing {
                    TaskTextEditor(text: $draft, placeholder: String(localized: "Edit your comment"), minHeight: 50, focus: $editFocused)
                    HStack {
                        Spacer()
                        Button("Cancel") { editing = false }
                        Button("Save") {
                            engine.editComment(comment, body: draft)
                            editing = false
                        }
                        .buttonStyle(.prominent)
                        .keyboardShortcut(editFocused ? KeyboardShortcut(.return, modifiers: .command) : nil)
                        .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    .controlSize(.small)
                } else {
                    MarkdownText(comment.body)
                }
                if hovering || comment.reactions.values.contains(where: { !$0.isEmpty }) { reactions }
            }
        }
        .padding(.vertical, 2)
        .onHover { hovering = $0 }
        .contextMenu { menu }
        .confirmationDialog("Delete your comment?", isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Comment", role: .destructive) { engine.deleteComment(comment) }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("It's removed from this task for everyone.")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("task.comment")
    }

    private var reactions: some View {
        HStack(spacing: 4) {
            ForEach(TaskComment.reactionKinds, id: \.key) { r in
                let who = (comment.reactions[r.key] ?? []).filter { !$0.isEmpty }
                let on = who.contains(engine.me ?? "")
                if !who.isEmpty || hovering {
                    Button { engine.toggleReaction(comment, r.key) } label: {
                        HStack(spacing: 3) {
                            Icon(r.icon, size: 11, relativeTo: .subheadline)
                            Text(who.isEmpty ? r.label : "\(who.count)").monospacedDigit()
                        }
                        .font(.subheadline)
                        .foregroundStyle(on ? Palette.ink : Palette.secondary)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 2)
                        .background(on ? Palette.highlightFill : Palette.raised, in: Capsule())
                        .overlay(Capsule().strokeBorder(on ? Palette.highlight.opacity(0.5) : Palette.separator, lineWidth: 0.5))
                    }
                    .buttonStyle(.plain)
                    .disabled(comment.pending)
                    .help(who.isEmpty ? r.label : "\(r.label): " + who.map(engine.firstName).formatted(.list(type: .and)))
                    .accessibilityLabel(who.isEmpty ? r.label : String(localized: "\(r.label), \(who.count)"))
                    .accessibilityAddTraits(on ? [.isSelected, .isToggle] : .isToggle)
                }
            }
        }
        .frame(minHeight: 20)
    }

    @ViewBuilder
    private var menu: some View {
        Menu {
            ForEach(TaskComment.reactionKinds, id: \.key) { r in
                let on = (comment.reactions[r.key] ?? []).contains(engine.me ?? "")
                Button { engine.toggleReaction(comment, r.key) } label: { Label(r.label, lucide: on ? "check" : r.icon) }
            }
        } label: { Label("React", lucide: "thumbs-up") }
        .disabled(comment.pending)
        Divider()
        Button {
            Clipboard.copy(comment.body)
            AppState.shared.toast = ToastMessage(text: String(localized: "Comment copied"), icon: "copy")
        } label: { Label("Copy Text", lucide: "copy") }
        Button {
            Clipboard.copy(AppState.shared.server.appURL(path: "/b/\(task.boardId)/t/\(task.id)").absoluteString + "#c-\(comment.id)")
            AppState.shared.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
        } label: { Label("Copy Link to Comment", lucide: "link") }
        Button {
            store.quote = "> " + comment.body.split(separator: "\n", omittingEmptySubsequences: false).joined(separator: "\n> ") + "\n\n"
        } label: { Label("Quote in a Reply", lucide: "quote") }
        .disabled(!store.canEdit)
        if mine && !comment.pending {
            Divider()
            Button { draft = comment.body; editing = true; editFocused = true } label: { Label("Edit Comment", lucide: "pencil") }
            Button(role: .destructive) { confirmDelete = true } label: { Label("Delete Comment…", lucide: "trash") }
        }
    }
}

/// A Mac text editor that grows with its text, with a placeholder.
struct TaskTextEditor: View {
    @Binding var text: String
    let placeholder: String
    var minHeight: CGFloat = 22
    var maxHeight: CGFloat = 180
    var focus: FocusState<Bool>.Binding? = nil

    var body: some View {
        ZStack(alignment: .topLeading) {
            // Sizes the editor to its text.
            Text(text.isEmpty ? " " : text + " ")
                .font(.body)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .frame(maxWidth: .infinity, minHeight: minHeight, alignment: .topLeading)
                .opacity(0)
                .accessibilityHidden(true)
            if text.isEmpty {
                Text(placeholder).font(.body).foregroundStyle(Palette.placeholder).padding(.horizontal, 5).padding(.vertical, 1).allowsHitTesting(false)
            }
            editor
        }
        .frame(maxHeight: maxHeight)
        .fixedSize(horizontal: false, vertical: true)
    }

    @ViewBuilder private var editor: some View {
        if let focus {
            TextEditor(text: $text).font(.body).scrollContentBackground(.hidden).focused(focus)
                .writingToolsBehavior(.complete)
        } else {
            TextEditor(text: $text).font(.body).scrollContentBackground(.hidden)
                .writingToolsBehavior(.complete)
        }
    }
}

/// Changes to the text being typed made through its text view, so they go on the window's undo
/// stack like typing (⌘Z takes back a picked mention or a cleared box). Setting the binding
/// instead would leave the text view's typing undo pointing at text that's no longer there.
@MainActor
enum TextViewEdit {
    /// Replaces the last `count` characters of the focused text view's text with `text`. False when
    /// no text view has focus or its text isn't `expected` (the caller then sets the binding).
    static func replaceEnd(of expected: String, dropping count: Int, with text: String) -> Bool {
        guard let view = NSApp.keyWindow?.firstResponder as? NSTextView, view.string == expected else { return false }
        let length = (view.string as NSString).length
        let tail = (String(expected.suffix(count)) as NSString).length
        view.insertText(text, replacementRange: NSRange(location: length - tail, length: tail))
        return true
    }
}

// MARK: - Composer

/// The comment box, pinned under the task: Markdown, @mentions (↑↓ and Return pick), pasted
/// screenshots attach, ⌘↩ posts.
struct TaskComposer: View {
    @Bindable var store: TaskStore
    let task: TaskDoc
    @State private var text = ""
    @State private var index = 0
    @FocusState private var focused: Bool

    private var engine: TaskEngine { .shared }

    private var people: [(id: String, name: String)] {
        engine.people(for: engine.board(task.boardId)).filter { $0 != engine.me }.map { (id: $0, name: engine.name($0)) }
    }

    private var matches: [(id: String, name: String)] {
        guard focused, let q = Mentions.query(in: text) else { return [] }
        return Mentions.matches(q, in: people)
    }

    var body: some View {
        let found = matches
        VStack(alignment: .leading, spacing: 6) {
            if !found.isEmpty {
                VStack(alignment: .leading, spacing: 1) {
                    ForEach(Array(found.enumerated()), id: \.element.id) { i, p in
                        Button { pick(p) } label: {
                            HStack(spacing: 8) {
                                Avatar(name: p.name, size: 20)
                                Text(p.name)
                                Spacer()
                            }
                            .padding(.horizontal, 6)
                            .padding(.vertical, 3)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .rowHighlight(selected: i == index)
                    }
                }
                .padding(4)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.separator, lineWidth: 0.5))
                .accessibilityIdentifier("task.mentions")
            }
            HStack(alignment: .bottom, spacing: 8) {
                let me = engine.me.map(engine.person)
                Avatar(name: me?.name ?? "", color: me?.color, image: me?.avatar, size: 24)
                    .padding(.bottom, 4)
                TaskTextEditor(text: $text, placeholder: String(localized: "Add a comment… @ to mention"), focus: $focused)
                    .padding(.horizontal, 6)
                    .padding(.vertical, 5)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(focused ? Palette.accent.opacity(0.6) : Palette.separator, lineWidth: focused ? 1 : 0.5))
                    .onKeyPress(phases: .down) { press in mentionKey(press, found) }
                    .onPasteCommand(of: [.png, .tiff, .fileURL]) { TaskPaste.attach($0, to: task) }
                    .accessibilityIdentifier("task.composer")
                let empty = text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                Button(action: post) {
                    Image(lucide: "send", size: 15)
                        .foregroundStyle(empty ? Palette.tertiary : Palette.onAccent)
                        .frame(width: 30, height: 26)
                        .background(empty ? Palette.raised : Palette.accent, in: RoundedRectangle(cornerRadius: 7, style: .continuous))
                }
                .buttonStyle(.plain)
                // Only while the composer has focus: elsewhere ⌘↩ is Task › Mark as Done.
                .keyboardShortcut(focused ? KeyboardShortcut(.return, modifiers: .command) : nil)
                .disabled(empty)
                .help("Post (⌘↩)")
                .accessibilityLabel("Post Comment")
                .accessibilityIdentifier("task.composer.send")
                .padding(.bottom, 2)
            }
            if focused {
                Text("⌘↩ to post · @ to mention · paste a screenshot to attach it").font(.subheadline).foregroundStyle(Palette.secondary)
                    .padding(.leading, 32)
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .onChange(of: store.quote) { _, q in
            guard let q else { return }
            text = q + text
            store.quote = nil
            focused = true
        }
        .onChange(of: text) { _, _ in index = 0 }
    }

    private func mentionKey(_ press: KeyPress, _ found: [(id: String, name: String)]) -> KeyPress.Result {
        guard !found.isEmpty else { return .ignored }
        switch press.key {
        case .downArrow: index = (index + 1) % found.count; return .handled
        case .upArrow: index = (index - 1 + found.count) % found.count; return .handled
        case .return, .tab:
            guard press.modifiers.isEmpty else { return .ignored }
            pick(found[min(index, found.count - 1)])
            return .handled
        case .escape:
            if !TextViewEdit.replaceEnd(of: text, dropping: 0, with: " ") { text += " " }
            return .handled
        default: return .ignored
        }
    }

    private func pick(_ p: (id: String, name: String)) {
        guard let q = Mentions.query(in: text) else { return }
        let first = p.name.split(separator: " ").first.map(String.init) ?? p.name
        if !TextViewEdit.replaceEnd(of: text, dropping: q.count + 1, with: "@" + first + " ") {
            text = String(text.dropLast(q.count + 1)) + "@" + first + " "
        }
        focused = true
    }

    private func post() {
        guard let live = engine.task(task.id) else { return }
        let body = text
        guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        engine.addComment(live, body: body)
        if !TextViewEdit.replaceEnd(of: text, dropping: text.count, with: "") { text = "" }
        if let last = engine.comments(of: task.id).last { store.scrollTarget = "c-\(last.id)" }
    }
}

// MARK: - History

struct TaskHistorySection: View {
    @Bindable var store: TaskStore
    @State private var expanded = false

    var body: some View {
        let lines = store.history
        if !lines.isEmpty {
            Section {
                ForEach(expanded ? lines : Array(lines.prefix(5))) { a in
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Avatar(name: a.who, size: 18).alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                        Text("\(Text(a.who).fontWeight(.medium)) \(a.text)")
                            .font(.callout)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        Text(RelTime.text(a.at)).font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                    .id("a-\(a.id)")
                    .listRowBackground(store.flash == "a-\(a.id)" ? Palette.highlightFill : nil)
                    .accessibilityElement(children: .combine)
                }
                if lines.count > 5 {
                    Button(expanded ? String(localized: "Show Less") : String(localized: "Show All \(lines.count)")) { Motion.perform { expanded.toggle() } }
                        .buttonStyle(.borderless)
                }
            } header: {
                Text("Activity")
            }
            .onChange(of: store.flash) { _, f in if f?.hasPrefix("a-") == true { expanded = true } }
        }
    }
}

// MARK: - Keni AI

/// Catch me up (what changed since you last looked) and Suggest steps (to a checklist or subtasks).
struct TaskKeniSection: View {
    @Bindable var store: TaskStore
    let task: TaskDoc

    var body: some View {
        Section {
            HStack(spacing: 8) {
                Button { store.catchUp() } label: {
                    Label { Text(store.keniBusy == .catchUp ? String(localized: "Keni AI Is Reading…") : String(localized: "Catch Me Up")) } icon: { KeniMark(size: 14) }
                }
                .accessibilityIdentifier("task.keni.catchUp")
                Button { store.suggestSteps() } label: {
                    Label { Text(store.keniBusy == .steps ? String(localized: "Keni AI Is Thinking…") : String(localized: "Suggest Steps")) } icon: { KeniMark(size: 14) }
                }
                .disabled(!store.canEdit)
                .accessibilityIdentifier("task.keni.steps")
                if store.keniBusy != nil { ProgressView().controlSize(.small) }
            }
            .disabled(store.keniBusy != nil)
            .controlSize(.small)
            if let s = store.summary {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(s.newCount > 0 ? String(localized: "Since you last looked (\(s.newCount) updates)") : String(localized: "Where this stands"))
                            .font(.subheadline.weight(.semibold))
                        Spacer()
                        Button { store.closeSummary() } label: { Icon("x", size: 12) }.buttonStyle(.borderless).accessibilityLabel("Close Summary")
                    }
                    if s.points.isEmpty {
                        Text("Nothing new to summarise.").foregroundStyle(Palette.secondary)
                    }
                    ForEach(s.points) { p in
                        HStack(alignment: .firstTextBaseline, spacing: 6) {
                            Text("•")
                            Text(p.text).frame(maxWidth: .infinity, alignment: .leading)
                            ForEach(Array(p.refs.prefix(3).enumerated()), id: \.offset) { i, ref in
                                Button("[\(i + 1)]") { jump(ref) }.buttonStyle(.link).font(.subheadline)
                            }
                        }
                    }
                    Text("Keni AI summary. Each point links to the comment or change it came from.").font(.subheadline).foregroundStyle(Palette.secondary)
                }
                .padding(10)
                .background(Palette.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityIdentifier("task.keni.summary")
            }
            if store.steps != nil {
                VStack(alignment: .leading, spacing: 6) {
                    Text("Suggested steps: edit, untick, then add").font(.subheadline.weight(.semibold))
                    ForEach(Binding(get: { store.steps ?? [] }, set: { store.steps = $0 })) { $step in
                        HStack {
                            Toggle("", isOn: $step.on).toggleStyle(.checkbox).labelsHidden()
                            TextField("Step", text: $step.text).labelsHidden().textFieldStyle(.plain)
                        }
                    }
                    HStack {
                        Button("Add to Checklist") { store.addSteps(asSubtasks: false) }.buttonStyle(.prominent)
                        Button("Add as Subtasks") { store.addSteps(asSubtasks: true) }
                        Spacer()
                        Button("Discard") { store.steps = nil }
                    }
                    .controlSize(.small)
                }
                .padding(10)
                .background(Palette.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityIdentifier("task.keni.steps.list")
            }
        } header: {
            Text("Keni AI")
        }
    }

    private func jump(_ ref: String) {
        if TaskEngine.shared.comments(of: task.id).contains(where: { $0.id == ref }) {
            store.scrollTarget = "c-\(ref)"
            store.flash = "c-\(ref)"
        } else {
            store.scrollTarget = "a-\(ref)"
            store.flash = "a-\(ref)"
        }
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            Motion.perform(Motion.highlightFade) { if store.flash?.hasSuffix(ref) == true { store.flash = nil } }
        }
    }
}

// MARK: - Where it shows, pull requests

/// Its home board and the other boards it also shows on (Also Show On…), and linked pull requests.
struct TaskWhereSection: View {
    @Bindable var store: TaskStore
    let task: TaskDoc
    @Environment(Router.self) private var router

    var body: some View {
        let engine = TaskEngine.shared
        let placements = engine.placements(of: task.id)
        let canAdd = engine.canPlace && task.parentId == nil && !task.homeHidden && store.canEdit
        if !placements.isEmpty || canAdd {
            Section {
                if let home = engine.board(task.boardId), !task.homeHidden {
                    row(icon: "house", board: home.name, list: home.lists.first { $0.id == task.listId }?.name, help: String(localized: "Home board. Open \(home.name)")) {
                        router.openBoard(home.id)
                    }
                } else {
                    Label("From a private board", lucide: "lock").foregroundStyle(Palette.secondary)
                        .help("Its home board is private to you. Everything else about the task is shared here.")
                }
                ForEach(placements) { p in
                    let b = engine.board(p.boardId)
                    HStack {
                        row(icon: "columns-3", board: b?.name ?? "", list: b?.lists.first { $0.id == p.listId }?.name, help: String(localized: "Open \(b?.name ?? "")")) {
                            router.openBoard(p.boardId)
                        }
                        if engine.myRole != "guest" {
                            Button { engine.unplace(p) } label: { Icon("x", size: 12).foregroundStyle(Palette.secondary) }
                                .buttonStyle(.borderless)
                                .help(String(localized: "Remove from \(b?.name ?? "")"))
                                .accessibilityLabel(String(localized: "Remove from \(b?.name ?? "")"))
                        }
                    }
                }
            } header: {
                HStack {
                    Text("Shows On")
                    Spacer()
                    if canAdd {
                        Button { store.placing = true } label: { Label("Also Show On…", lucide: "copy-plus") }
                            .buttonStyle(.borderless)
                            .controlSize(.small)
                            .accessibilityIdentifier("task.alsoShowOn")
                    }
                }
            }
        }
        if !task.prs.isEmpty {
            Section("Pull Requests") {
                ForEach(task.prs) { p in
                    Button { if let u = p.url { Platform.open(u) } } label: {
                        HStack(spacing: 8) {
                            Icon("git-pull-request", size: 14).foregroundStyle(Palette.secondary)
                            Text(p.title).lineLimit(1)
                            Spacer(minLength: 6)
                            Text("\(p.repo)#\(p.number)").font(.subheadline).foregroundStyle(Palette.secondary).lineLimit(1)
                            LabelChip(name: p.state, tone: ["merged": "lavender", "open": "teal"][p.state] ?? "gray")
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .help(p.url?.absoluteString ?? "")
                    .contextMenu {
                        if let u = p.url {
                            Button { Platform.open(u) } label: { Label("Open in Browser", lucide: "arrow-up-right") }
                            Button { Clipboard.copy(u) } label: { Label("Copy Link", lucide: "link") }
                        }
                    }
                }
            }
        }
    }

    private func row(icon: String, board: String, list: String?, help: String, open: @escaping () -> Void) -> some View {
        Button(action: open) {
            HStack(spacing: 6) {
                Icon(icon, size: 14).foregroundStyle(Palette.secondary)
                Text(board).fontWeight(.medium).lineLimit(1)
                if let list { Text("· \(list)").foregroundStyle(Palette.secondary).lineLimit(1) }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .help(help)
    }
}
