import SwiftUI
import TaskeniKit

/// Keni AI: ask about the work you can see, or describe a change. Answers can propose changes,
/// which apply only when you tap Apply (one Undo for the batch where Undo is possible). Chats are
/// saved per workspace; the title menu switches, renames and deletes them.
///
/// Push it, or present it in a sheet with `NavigationStack { AssistantView(isSheet: true) }`.
struct AssistantView: View {
    var isSheet = false
    /// Closes it when shown as the iPad's side panel (not a sheet, so `dismiss` doesn't apply).
    var close: (() -> Void)? = nil
    /// A question to start with ("Ask Keni AI about this"); it replaces the draft.
    var question: String? = nil

    @Environment(\.dismiss) private var dismiss
    @State private var store = KeniStore()
    @State private var renaming = false
    @State private var newTitle = ""
    @State private var confirmDelete = false
    @FocusState private var composerFocused: Bool
    /// How far the chat is dragged left to show each message's time (as in Messages). Kept in its
    /// own object so only the offset and the times read it, not this whole conversation.
    @State private var reveal = KeniReveal()
    private let timeRoom: CGFloat = 64

    /// The Keni AI help article on what a request sends to the model provider.
    private static let dataHelpURL = URL(string: "https://taskeni.app/help/ai/what-data-ai-helpers-send")!

    var body: some View {
        content
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .tkPage()
            .safeAreaInset(edge: .top, spacing: 0) { header }
            .safeAreaInset(edge: .bottom, spacing: 0) { composer }
            // An alert, not a second sheet over the Keni AI sheet.
            .alert("Rename chat", isPresented: $renaming) {
                TextField("Chat name", text: $newTitle)
                Button("Cancel", role: .cancel) {}
                Button("Save") { Task { await store.rename(newTitle) } }
                    .disabled(newTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
            }
            .tkConfirm(isPresented: $confirmDelete, title: "Delete “\(store.current?.title ?? "this chat")”?",
                       message: "Its messages go too.", confirmTitle: "Delete chat", destructive: true) {
                Task { await store.deleteCurrent() }
            }
            .task {
                if let question, !question.isEmpty { store.draft = question }
                await store.start()
                if question != nil { composerFocused = true }
            }
    }

    // MARK: header

    /// The web's assistant panel head: the mark and the chat's name (a menu of chats), new chat,
    /// and close.
    private var header: some View {
        HStack(spacing: 8) {
            Menu { chatMenu } label: {
                HStack(spacing: 8) {
                    KeniMark(size: 26)
                    Text(store.current?.title ?? "Keni AI")
                        .font(TK.Font.headline)
                        .foregroundStyle(TK.ink)
                        .lineLimit(1)
                    TKIcon("chevron-down", size: 14).foregroundStyle(TK.ink3)
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .disabled(store.status?.configured != true || store.busy)
            .accessibilityLabel("\(store.current?.title ?? "New chat"), switch chats")
            Spacer(minLength: 8)
            TKIconButton(icon: "plus", label: "New chat", variant: .secondary, size: .md) {
                Task { await store.open(nil) }
                composerFocused = true
            }
            .disabled(store.threadId == nil || store.busy || store.status?.ready != true)
            if close != nil || isSheet {
                TKIconButton(icon: "x", label: "Close Keni AI", variant: .secondary, size: .md) {
                    if let close { close() } else { dismiss() }
                }
            }
        }
        .padding(.horizontal, TK.pagePad)
        .padding(.top, 12)
        .padding(.bottom, 12)
        .background(TK.page)
        .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
    }

    /// New chat, recent chats (the open one ticked), then rename and delete for the open one.
    @ViewBuilder
    private var chatMenu: some View {
        Button("New chat", systemImage: "plus") {
            Task { await store.open(nil) }
            composerFocused = true
        }
        if !store.threads.isEmpty {
            Section("Recent chats") {
                ForEach(store.threads) { t in
                    Button {
                        Task { await store.open(t.id) }
                    } label: {
                        if t.id == store.threadId {
                            Label(t.title, systemImage: "checkmark")
                        } else {
                            Text(t.title)
                        }
                        if let when = KeniTime.date(t.updatedAt).map(KeniTime.short) { Text(when) }
                    }
                }
                if store.threadsCursor != nil {
                    Button("Show more chats", systemImage: "chevron.down") { Task { await store.loadThreads(more: true) } }
                }
            }
        }
        if let current = store.current {
            Section {
                Button("Rename this chat", systemImage: "pencil") {
                    newTitle = current.title
                    renaming = true
                }
                Button("Delete this chat", systemImage: "trash", role: .destructive) { confirmDelete = true }
            }
        }
    }

    // MARK: conversation

    @ViewBuilder
    private var content: some View {
        if let status = store.status {
            if !status.configured {
                notice(icon: nil, title: "Keni AI isn’t available yet", message: "Keni AI isn’t set up on this server yet.")
            } else {
                conversation
            }
        } else if let e = store.statusError {
            notice(icon: "wifi.exclamationmark", title: "Couldn’t open Keni AI", message: e) {
                TKButton("Try again", variant: .secondary) { Task { await store.start() } }
            }
        } else {
            TKSpinner(size: 20).foregroundStyle(TK.ink3).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 24) {
                    if store.messagesCursor != nil {
                        TKButton("Earlier messages", icon: "chevron-up", variant: .secondary, size: .sm) { Task { await store.loadMessages(earlier: true) } }
                            .frame(maxWidth: .infinity)
                    }
                    if isEmpty { emptyState }
                    ForEach(Array(store.messages.enumerated()), id: \.element.id) { i, m in
                        let at = KeniTime.date(m.createdAt)
                        // One view per message: the day divider (when the day changes: Today,
                        // Yesterday, Mon 28 Oct) and the message share a stack.
                        VStack(alignment: .leading, spacing: 24) {
                            if let at, i == 0 || !Calendar.current.isDate(at, inSameDayAs: KeniTime.date(store.messages[i - 1].createdAt) ?? at) {
                                dayDivider(at)
                            }
                            Group {
                                if m.isUser { UserBubble(text: m.text) } else { AnswerView(m: m, store: store) }
                            }
                            .overlay(alignment: m.isUser ? .trailing : .topTrailing) {
                                if let at { MessageTime(at: at, reveal: reveal, room: timeRoom) }
                            }
                            .accessibilityHint(at.map { "Sent \(KeniTime.day($0)), \(KeniTime.time($0))" } ?? "")
                        }
                    }
                    if let q = store.pending {
                        UserBubble(text: q)
                        ThinkingRow()
                    }
                    if let e = store.error {
                        TKLabel(e, icon: "triangle-alert")
                            .font(TK.Font.bodySm)
                            .foregroundStyle(TK.ink)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Tone.of("amber").bg, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                // The whole transcript slides together; only this offset reads the drag.
                .modifier(RevealOffset(reveal: reveal))
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            // Drag left to see when each message was sent; let go and the times slide away.
            .gesture(TKSwipePan(changed: { [reveal, timeRoom] dx in reveal.x = min(timeRoom, max(0, -dx) * 0.8) },
                                // Back on the spring, at the speed the finger let go.
                                ended: { [reveal] v in tkWithAnimation(TK.Motion.release(velocity: -0.8 * v, distance: -reveal.x)) { reveal.x = 0 } },
                                cancelled: { [reveal] in tkWithAnimation(TK.Motion.spring) { reveal.x = 0 } }))
            .refreshable { await store.loadMessages() }
            .onChange(of: store.messages.last?.id) { _, _ in scrollDown(proxy) }
            .onChange(of: store.pending) { _, _ in scrollDown(proxy) }
            .onChange(of: store.threadId) { _, _ in scrollDown(proxy, animated: false) }
            .onAppear { scrollDown(proxy, animated: false) }
        }
    }

    private func dayDivider(_ d: Date) -> some View {
        HStack(spacing: 8) {
            Rectangle().fill(TK.borderSubtle).frame(height: 1)
            Text(KeniTime.day(d)).font(TK.Font.label).foregroundStyle(TK.ink3).fixedSize()
            Rectangle().fill(TK.borderSubtle).frame(height: 1)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    private var isEmpty: Bool {
        store.pending == nil && store.messages.isEmpty && !(store.threadId != nil && store.loadingMessages)
    }

    /// Skipped on the welcome screen: scrolling short content to its bottom pulls it down, then it bounces back.
    private func scrollDown(_ proxy: ScrollViewProxy, animated: Bool = true) {
        guard !isEmpty else { return }
        DispatchQueue.main.async {
            if animated { tkWithAnimation(TK.Motion.spring) { proxy.scrollTo("bottom", anchor: .bottom) } } else { proxy.scrollTo("bottom", anchor: .bottom) }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 16) {
            KeniMark(size: 48)
            Text("Hi, I’m Keni AI")
                .font(TK.Font.h2)
                .foregroundStyle(TK.ink)
            Text("Ask about the work you can see, or describe a change to tasks, boards, lists, or rules. Nothing changes until you tap Apply.")
                .font(TK.Font.body)
                .foregroundStyle(TK.ink2)
                .fixedSize(horizontal: false, vertical: true)
            // Where questions go: the HIG asks AI features to say what they send and store.
            VStack(alignment: .leading, spacing: 4) {
                Text("Keni AI sends your question and the work it needs, only what you can see, to a third-party model provider.")
                    .font(TK.Font.meta)
                    .foregroundStyle(TK.ink3)
                    .fixedSize(horizontal: false, vertical: true)
                Link(destination: Self.dataHelpURL) {
                    Text("How Keni AI uses your data")
                        .font(TK.Font.meta.weight(.medium))
                        .foregroundStyle(TK.ink2)
                        .underline()
                        .frame(minHeight: 44, alignment: .leading)
                        .contentShape(Rectangle())
                }
                .accessibilityHint("Opens taskeni.app")
            }
            if store.status?.ready == true {
                VStack(spacing: 8) {
                    ForEach(KeniText.examples, id: \.self) { x in
                        Button {
                            store.draft = x
                            composerFocused = true
                        } label: {
                            HStack {
                                Text(x).font(TK.Font.bodySm).foregroundStyle(TK.ink).multilineTextAlignment(.leading)
                                Spacer(minLength: 8)
                                TKIcon("arrow-up-right", size: 14).foregroundStyle(TK.ink3).accessibilityHidden(true)
                            }
                            .padding(.horizontal, 16)
                            .padding(.vertical, 12)
                            .frame(minHeight: TK.Phone.control)
                            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(TK.borderSubtle) }
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.top, 4)
            }
        }
        .padding(.top, 24)
    }

    /// `icon` nil shows the Keni AI mark.
    private func notice(icon: String?, title: String, message: String, @ViewBuilder action: () -> some View = { EmptyView() }) -> some View {
        VStack(spacing: 12) {
            if let icon {
                TKIcon(TKIconLibrary.lucide(icon), size: 28, weight: 1.25).foregroundStyle(TK.ink3).accessibilityHidden(true)
            } else {
                KeniMark(size: 48)
            }
            Text(title).font(TK.Font.h4).foregroundStyle(TK.ink)
            Text(message).font(TK.Font.bodySm).foregroundStyle(TK.ink2).multilineTextAlignment(.center)
            action()
        }
        .padding(32)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: composer

    @ViewBuilder
    private var composer: some View {
        if let status = store.status, status.configured {
            VStack(spacing: 0) {
                Rectangle().fill(TK.borderSubtle).frame(height: 1)
                Group {
                    if !status.enabled {
                        offNotice(status)
                    } else if status.exhausted {
                        Text("This workspace has used its Keni AI credits for the month. They renew on the 1st.")
                            .font(TK.Font.bodySm)
                            .foregroundStyle(TK.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Tone.of("amber").bg, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                    } else {
                        VStack(alignment: .leading, spacing: 8) {
                            inputRow
                            Text("Keni can get things wrong. Check before you apply.")
                                .font(TK.Font.meta)
                                .foregroundStyle(TK.ink3)
                                .frame(maxWidth: .infinity, alignment: .center)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 12)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            // White bar under the home indicator, as under task comments.
            .background(TK.surface.ignoresSafeArea())
        }
    }

    private func offNotice(_ status: KeniStatus) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Keni AI is off for this workspace. While it’s off, nothing from this workspace is sent anywhere." + (status.canManage ? "" : " An owner or admin can turn it on."))
                .font(TK.Font.bodySm)
                .foregroundStyle(TK.ink)
                .fixedSize(horizontal: false, vertical: true)
            if status.canManage {
                Button { Task { await store.turnOn() } } label: {
                    KeniLabel(title: "Turn on Keni AI", size: 20).font(TK.Font.bodySm.weight(.medium))
                }
                .buttonStyle(SettingsActionStyle(primary: true))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// The same message box as task comments (TKComposerField).
    private var inputRow: some View {
        TKComposerField(placeholder: "Ask Keni AI…", text: Binding(get: { store.draft }, set: { store.draft = $0 }),
                        focus: $composerFocused, busy: store.busy, sendLabel: "Ask") { send() }
            .accessibilityLabel("Ask Keni AI about your work, or describe a change")
    }

    private var canSend: Bool { !store.busy && !store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }

    private func send() {
        guard canSend else { return }
        Haptics.tap()
        Task { await store.ask() }
    }
}

/// The Keni AI mark, the same as on the web (public/brand/keni-ai-mark.svg): the yellow mark on
/// its black tile, in both light and dark mode.
struct KeniMark: View {
    var size: CGFloat = 28
    var body: some View {
        Image("KeniMark")
            .renderingMode(.original)
            .resizable()
            .interpolation(.high)
            .frame(width: size, height: size)
            .accessibilityHidden(true)
    }
}

/// A "Keni AI" label with the real mark, for toolbars, menus and the sidebar.
struct KeniLabel: View {
    var title = "Keni AI"
    var size: CGFloat = 22
    var body: some View {
        Label { Text(title) } icon: { KeniMark(size: size) }
    }
}

private struct UserBubble: View {
    let text: String
    var body: some View {
        HStack {
            Spacer(minLength: 48)
            Text(text)
                .font(TK.Font.body)
                .foregroundStyle(TK.ink)
                .textSelection(.enabled)
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .background(TK.muted, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                .accessibilityLabel("You asked: \(text)")
        }
    }
}

/// The drag that shows message times, shared by the transcript's offset and each time label.
@MainActor
@Observable
private final class KeniReveal {
    var x: CGFloat = 0
}

/// Slides the transcript left by the drag (only this modifier re-runs while dragging).
private struct RevealOffset: ViewModifier {
    let reveal: KeniReveal
    func body(content: Content) -> some View { content.offset(x: -reveal.x) }
}

/// A message's time, out past its trailing edge, fading in as the transcript slides left.
private struct MessageTime: View {
    let at: Date
    let reveal: KeniReveal
    let room: CGFloat
    var body: some View {
        if reveal.x > 0 {
            Text(KeniTime.time(at))
                .font(TK.Font.meta).monospacedDigit()
                .foregroundStyle(TK.ink3)
                .fixedSize()
                .offset(x: room + 8)
                .opacity(Double(reveal.x / room))
                .accessibilityHidden(true)
        }
    }
}

private struct ThinkingRow: View {
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body: some View {
        HStack(spacing: 12) {
            // A slow breath while Keni AI works; still under Reduce Motion.
            KeniMark(size: 26)
                .scaleEffect(reduceMotion ? 1 : on ? 1.06 : 0.94)
                .animation(reduceMotion ? nil : .easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: on)
            Text("Looking through the work you can see…")
                .font(TK.Font.bodySm)
                .foregroundStyle(TK.ink3)
        }
        .onAppear { on = true }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

/// One answer: its text, the changes it proposes (tick, Apply, Discard), what happened to
/// earlier ones, share links made just now, what was left out, and the credits it used.
private struct AnswerView: View {
    let m: KeniMessage
    let store: KeniStore

    var body: some View {
        let proposed = m.proposedIndexes
        let done = m.changes.indices.filter { !m.changes[$0].isProposed }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                KeniMark(size: 26)
                if !m.text.isEmpty {
                    Text(KeniText.markdown(m.text))
                        .font(TK.Font.body)
                        .foregroundStyle(TK.ink)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            // Says who wrote it (the person's questions read "You asked: …").
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Keni: \(String(KeniText.markdown(m.text).characters))")
            .accessibilityHidden(m.text.isEmpty)
            if !proposed.isEmpty { proposedCard(proposed) }
            if !done.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(done, id: \.self) { i in
                        let c = m.changes[i]
                        let tag = KeniText.stateTag(c.state)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(tag.label)
                                .font(TK.Font.meta.weight(.medium))
                                .foregroundStyle(Tone.of(tag.tone).fg)
                                .padding(.horizontal, 8)
                                .frame(height: 20)
                                .background(Tone.of(tag.tone).bg, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.line).font(TK.Font.bodySm).foregroundStyle(c.state == "applied" ? TK.ink : TK.ink2)
                                if let n = c.stateNote { Text(n).font(TK.Font.meta).foregroundStyle(TK.ink3) }
                            }
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
                .padding(.leading, 36)
            }
            ForEach(store.links[m.id] ?? [], id: \.index) { l in
                HStack(spacing: 8) {
                    Text(l.url.absoluteString)
                        .font(TK.Font.meta.monospaced())
                        .foregroundStyle(TK.ink)
                        .lineLimit(2)
                        .textSelection(.enabled)
                        .padding(12)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(TK.muted, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                    Button {
                        Clipboard.copy(l.url)
                        AppState.shared.toast = ToastMessage(text: "Link copied", icon: "link")
                    } label: { TKLabel("Copy", icon: "copy") }
                        .buttonStyle(WebButtonStyle(kind: .outline, height: 32))
                }
                .padding(.leading, 36)
            }
            if store.canUndo(m) {
                TKButton("Undo these changes", icon: "repeat", variant: .secondary, size: .sm) { Task { await store.undoLast(m.id) } }
                .padding(.leading, 36)
            }
            if !m.dropped.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Left out").font(TK.Font.meta.weight(.medium)).foregroundStyle(TK.ink2)
                    ForEach(m.dropped, id: \.self) { d in
                        Text("• " + d).font(TK.Font.meta).foregroundStyle(TK.ink3)
                    }
                }
                .padding(.leading, 36)
            }
            if let note = m.note { Text(note).font(TK.Font.meta).foregroundStyle(TK.ink3).padding(.leading, 36) }
            if let credits = m.credits { Text("Used \(KeniText.credits(credits)).").font(TK.Font.meta).foregroundStyle(TK.ink3).padding(.leading, 36) }
        }
        .accessibilityElement(children: .contain)
    }

    private func proposedCard(_ proposed: [Int]) -> some View {
        let chosen = store.chosen(m).intersection(proposed)
        let notUndoable = chosen.filter { !m.changes[$0].coversUndo }.count
        let applying = store.applying == m.id
        return VStack(alignment: .leading, spacing: 12) {
            Text("Proposed changes").font(TK.Font.meta.weight(.medium)).foregroundStyle(TK.ink2)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(proposed.enumerated()), id: \.element) { n, i in
                    let c = m.changes[i]
                    let on = chosen.contains(i)
                    // One view per change: the row and the divider under it.
                    VStack(alignment: .leading, spacing: 0) {
                        Button { store.toggle(m, i) } label: {
                            HStack(alignment: .top, spacing: 12) {
                                TKCheckbox(on: on).padding(.top, 1)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(c.line).font(TK.Font.bodySm).foregroundStyle(TK.ink).multilineTextAlignment(.leading)
                                    if let w = c.warn ?? (c.coversUndo ? nil : "Undo doesn’t cover this.") {
                                        Text(w).font(TK.Font.meta).foregroundStyle(TK.ink3).multilineTextAlignment(.leading)
                                    }
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 12)
                            .padding(.horizontal, 12)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(applying)
                        .accessibilityAddTraits(on ? .isSelected : [])
                        if n < proposed.count - 1 { Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.leading, 40) }
                    }
                }
            }
            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
            .overlay { RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.borderSubtle) }
            Text("Nothing changes until you tap Apply. " + (notUndoable == 0 ? "One Undo reverts the whole batch." : notUndoable == chosen.count ? "Undo doesn’t cover these." : "One Undo reverts the rest of the batch."))
                .font(TK.Font.meta)
                .foregroundStyle(TK.ink3)
            HStack(spacing: 12) {
                Spacer()
                TKButton("Discard", variant: .subtle, size: .sm) { Task { await store.discard(m) } }
                    .disabled(applying)
                TKButton(chosen.count == 1 ? "Apply 1 change" : "Apply \(chosen.count) changes", icon: "check", variant: .primary, size: .sm, loading: applying) {
                    Task { await store.apply(m) }
                }
                .disabled(chosen.isEmpty || applying)
            }
        }
        .padding(.leading, 36)
    }
}
