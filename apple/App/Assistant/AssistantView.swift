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

    var body: some View {
        content
            .background(Theme.background.ignoresSafeArea())
            .inlineTitle()
            .toolbar { toolbar }
            .safeAreaInset(edge: .bottom, spacing: 0) { composer }
            .alert("Rename chat", isPresented: $renaming) {
                TextField("Chat name", text: $newTitle)
                Button("Cancel", role: .cancel) {}
                Button("Save") { Task { await store.rename(newTitle) } }
            }
            .confirmationDialog("Delete “\(store.current?.title ?? "this chat")”?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Delete chat", role: .destructive) { Task { await store.deleteCurrent() } }
            } message: {
                Text("Its messages go too.")
            }
            .task {
                if let question, !question.isEmpty { store.draft = question }
                await store.start()
                if question != nil { composerFocused = true }
            }
    }

    // MARK: toolbar

    @ToolbarContentBuilder
    private var toolbar: some ToolbarContent {
        ToolbarItem(placement: .principal) {
            Menu {
                Button { Task { await store.open(nil) }; composerFocused = true } label: { Label("New chat", systemImage: "square.and.pencil") }
                if !store.threads.isEmpty {
                    Section("Recent chats") {
                        ForEach(store.threads) { t in
                            Button { Task { await store.open(t.id) } } label: {
                                if t.id == store.threadId { Label(t.title, systemImage: "checkmark") } else { Text(t.title) }
                            }
                        }
                        if store.threadsCursor != nil {
                            Button { Task { await store.loadThreads(more: true) } } label: { Label("Show more chats", systemImage: "chevron.down") }
                        }
                    }
                }
                if let current = store.current {
                    Section {
                        Button { newTitle = current.title; renaming = true } label: { Label("Rename this chat", systemImage: "pencil") }
                        Button(role: .destructive) { confirmDelete = true } label: { Label("Delete this chat", systemImage: "trash") }
                    }
                }
            } label: {
                HStack(spacing: 4) {
                    Text(store.current?.title ?? "Keni AI")
                        .font(.geist(.headline))
                        .foregroundStyle(Theme.ink)
                        .lineLimit(1)
                    Image(systemName: "chevron.down.circle.fill")
                        .font(.geist(.footnote))
                        .symbolRenderingMode(.hierarchical)
                        .foregroundStyle(Theme.ink2)
                }
                .frame(maxWidth: 260)
            }
            .plainMenu()
            .disabled(store.status?.configured != true || store.busy)
            .accessibilityLabel("\(store.current?.title ?? "New chat"), switch chats")
        }
        if let close {
            ToolbarItem(placement: .cancellationAction) {
                Button(action: close) { Image(systemName: "xmark") }
                    .accessibilityLabel("Close Keni AI")
            }
        } else if isSheet {
            ToolbarItem(placement: .cancellationAction) { Button("Done") { dismiss() } }
        }
        ToolbarItem(placement: .primaryAction) {
            Button { Task { await store.open(nil) }; composerFocused = true } label: { Label("New chat", systemImage: "square.and.pencil") }
                .disabled(store.threadId == nil || store.busy || store.status?.ready != true)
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
                Button("Try again") { Task { await store.start() } }.buttonStyle(.bordered)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private var conversation: some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 22) {
                    if store.messagesCursor != nil {
                        Button { Task { await store.loadMessages(earlier: true) } } label: {
                            Label("Earlier messages", systemImage: "chevron.up").font(.geist(.subheadline).weight(.medium))
                        }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                    }
                    if isEmpty { emptyState }
                    ForEach(store.messages) { m in
                        if m.isUser { UserBubble(text: m.text) } else { AnswerView(m: m, store: store) }
                    }
                    if let q = store.pending {
                        UserBubble(text: q)
                        ThinkingRow()
                    }
                    if let e = store.error {
                        Label(e, systemImage: "exclamationmark.triangle.fill")
                            .font(.geist(.subheadline))
                            .foregroundStyle(Theme.ink)
                            .padding(12)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(Tone.of("amber").bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .refreshable { await store.loadMessages() }
            .onChange(of: store.messages.last?.id) { _, _ in scrollDown(proxy) }
            .onChange(of: store.pending) { _, _ in scrollDown(proxy) }
            .onChange(of: store.threadId) { _, _ in scrollDown(proxy, animated: false) }
            .onAppear { scrollDown(proxy, animated: false) }
        }
    }

    private var isEmpty: Bool {
        store.pending == nil && store.messages.isEmpty && !(store.threadId != nil && store.loadingMessages)
    }

    private func scrollDown(_ proxy: ScrollViewProxy, animated: Bool = true) {
        DispatchQueue.main.async {
            if animated { withAnimation(.snappy) { proxy.scrollTo("bottom", anchor: .bottom) } } else { proxy.scrollTo("bottom", anchor: .bottom) }
        }
    }

    private var emptyState: some View {
        VStack(alignment: .leading, spacing: 14) {
            KeniMark(size: 48)
            Text("Hi, I’m Keni AI")
                .font(.geist(.title2).weight(.semibold))
                .foregroundStyle(Theme.ink)
            Text("Ask about the work you can see, or describe a change to tasks, boards, lists, or rules. Nothing changes until you tap Apply.")
                .font(.geist(.body))
                .foregroundStyle(Theme.ink2)
                .fixedSize(horizontal: false, vertical: true)
            if store.status?.ready == true {
                VStack(spacing: 8) {
                    ForEach(KeniText.examples, id: \.self) { x in
                        Button {
                            store.draft = x
                            composerFocused = true
                        } label: {
                            HStack {
                                Text(x).font(.geist(.subheadline)).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
                                Spacer(minLength: 8)
                                Image(systemName: "arrow.up.left").font(.geist(.caption).weight(.semibold)).foregroundStyle(Theme.ink3).accessibilityHidden(true)
                            }
                            .padding(.horizontal, 14)
                            .padding(.vertical, 12)
                            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.line))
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
                Image(systemName: icon).font(.geist(.largeTitle)).foregroundStyle(Theme.ink3).accessibilityHidden(true)
            } else {
                KeniMark(size: 48)
            }
            Text(title).font(.geist(.headline)).foregroundStyle(Theme.ink)
            Text(message).font(.geist(.subheadline)).foregroundStyle(Theme.ink2).multilineTextAlignment(.center)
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
                Divider().opacity(0.5)
                Group {
                    if !status.enabled {
                        offNotice(status)
                    } else if status.exhausted {
                        Text("This workspace has used its Keni AI credits for the month. They renew on the 1st.")
                            .font(.geist(.subheadline))
                            .foregroundStyle(Theme.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .padding(12)
                            .background(Tone.of("amber").bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    } else {
                        inputRow
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 10)
                .padding(.bottom, 10)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .background(.bar)
        }
    }

    private func offNotice(_ status: KeniStatus) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Keni AI is off for this workspace. While it’s off, nothing from this workspace is sent anywhere." + (status.canManage ? "" : " An owner or admin can turn it on."))
                .font(.geist(.subheadline))
                .foregroundStyle(Theme.ink)
                .fixedSize(horizontal: false, vertical: true)
            if status.canManage {
                Button { Task { await store.turnOn() } } label: {
                    KeniLabel(title: "Turn on Keni AI", size: 20).font(.geist(.subheadline).weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.action)
                .foregroundStyle(Theme.onAction)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var inputRow: some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField("Ask Keni AI, or describe a change…", text: Binding(get: { store.draft }, set: { store.draft = $0 }), axis: .vertical)
                .lineLimit(1...6)
                .font(.geist(.body))
                .focused($composerFocused)
                .submitLabel(.send)
                .onSubmit { send() }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.line))
                .accessibilityLabel("Ask Keni AI about your work, or describe a change")
            Button(action: send) {
                Group {
                    if store.busy { ProgressView().tint(Theme.onAction) } else { Image(systemName: "arrow.up").font(.geist(.body).weight(.bold)) }
                }
                .frame(width: 40, height: 40)
                .background(canSend || store.busy ? Theme.action : Theme.muted, in: Circle())
                .foregroundStyle(canSend || store.busy ? Theme.onAction : Theme.ink3)
            }
            .disabled(!canSend)
            .accessibilityLabel(store.busy ? "Thinking" : "Ask")
        }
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
                .font(.geist(.body))
                .foregroundStyle(Theme.ink)
                .textSelection(.enabled)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Theme.muted, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityLabel("You asked: \(text)")
        }
    }
}

private struct ThinkingRow: View {
    @State private var on = false
    var body: some View {
        HStack(spacing: 10) {
            KeniMark(size: 26)
                .scaleEffect(on ? 1.06 : 0.94)
                .animation(.easeInOut(duration: 0.8).repeatForever(autoreverses: true), value: on)
            Text("Looking through the work you can see…")
                .font(.geist(.subheadline))
                .foregroundStyle(Theme.ink3)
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
            HStack(alignment: .top, spacing: 10) {
                KeniMark(size: 26)
                if !m.text.isEmpty {
                    Text(KeniText.markdown(m.text))
                        .font(.geist(.body))
                        .foregroundStyle(Theme.ink)
                        .textSelection(.enabled)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
            if !proposed.isEmpty { proposedCard(proposed) }
            if !done.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(done, id: \.self) { i in
                        let c = m.changes[i]
                        let tag = KeniText.stateTag(c.state)
                        HStack(alignment: .firstTextBaseline, spacing: 8) {
                            Text(tag.label)
                                .font(.geist(.caption).weight(.semibold))
                                .foregroundStyle(Tone.of(tag.tone).fg)
                                .padding(.horizontal, 7)
                                .padding(.vertical, 2)
                                .background(Tone.of(tag.tone).bg, in: Capsule())
                            VStack(alignment: .leading, spacing: 2) {
                                Text(c.line).font(.geist(.subheadline)).foregroundStyle(c.state == "applied" ? Theme.ink : Theme.ink2)
                                if let n = c.stateNote { Text(n).font(.geist(.caption)).foregroundStyle(Theme.ink3) }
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
                        .font(.geist(.caption).monospaced())
                        .foregroundStyle(Theme.ink)
                        .lineLimit(2)
                        .textSelection(.enabled)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(Theme.muted, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    Button {
                        Clipboard.copy(l.url)
                        AppState.shared.toast = ToastMessage(text: "Link copied", icon: "link")
                    } label: { Label("Copy", systemImage: "doc.on.doc") }
                        .buttonStyle(.bordered)
                }
                .padding(.leading, 36)
            }
            if store.canUndo(m) {
                Button { Task { await store.undoLast(m.id) } } label: {
                    Label("Undo these changes", systemImage: "arrow.uturn.backward").font(.geist(.subheadline).weight(.medium))
                }
                .buttonStyle(.bordered)
                .padding(.leading, 36)
            }
            if !m.dropped.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Left out").font(.geist(.footnote).weight(.semibold)).foregroundStyle(Theme.ink2)
                    ForEach(m.dropped, id: \.self) { d in
                        Text("• " + d).font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                    }
                }
                .padding(.leading, 36)
            }
            if let note = m.note { Text(note).font(.geist(.caption)).foregroundStyle(Theme.ink3).padding(.leading, 36) }
            if let credits = m.credits { Text("Used \(KeniText.credits(credits)).").font(.geist(.caption)).foregroundStyle(Theme.ink3).padding(.leading, 36) }
        }
        .accessibilityElement(children: .contain)
    }

    private func proposedCard(_ proposed: [Int]) -> some View {
        let chosen = store.chosen(m).intersection(proposed)
        let notUndoable = chosen.filter { !m.changes[$0].coversUndo }.count
        let applying = store.applying == m.id
        return VStack(alignment: .leading, spacing: 10) {
            Text("Proposed changes").font(.geist(.footnote).weight(.semibold)).foregroundStyle(Theme.ink2)
            VStack(alignment: .leading, spacing: 0) {
                ForEach(Array(proposed.enumerated()), id: \.element) { n, i in
                    let c = m.changes[i]
                    let on = chosen.contains(i)
                    Button { store.toggle(m, i) } label: {
                        HStack(alignment: .top, spacing: 10) {
                            Image(systemName: on ? "checkmark.circle.fill" : "circle")
                                .font(.geist(.title3))
                                .foregroundStyle(on ? Theme.ink : Theme.ink3)
                            VStack(alignment: .leading, spacing: 3) {
                                Text(c.line).font(.geist(.subheadline)).foregroundStyle(Theme.ink).multilineTextAlignment(.leading)
                                if let w = c.warn ?? (c.coversUndo ? nil : "Undo doesn’t cover this.") {
                                    Text(w).font(.geist(.caption)).foregroundStyle(Theme.ink3).multilineTextAlignment(.leading)
                                }
                            }
                            Spacer(minLength: 0)
                        }
                        .padding(.vertical, 10)
                        .padding(.horizontal, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .disabled(applying)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    if n < proposed.count - 1 { Divider().padding(.leading, 44) }
                }
            }
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Theme.line))
            Text("Nothing changes until you tap Apply. " + (notUndoable == 0 ? "One Undo reverts the whole batch." : notUndoable == chosen.count ? "Undo doesn’t cover these." : "One Undo reverts the rest of the batch."))
                .font(.geist(.caption))
                .foregroundStyle(Theme.ink3)
            HStack(spacing: 10) {
                Spacer()
                Button("Discard") { Task { await store.discard(m) } }
                    .buttonStyle(.bordered)
                    .disabled(applying)
                Button {
                    Task { await store.apply(m) }
                } label: {
                    HStack(spacing: 6) {
                        if applying { ProgressView().tint(Theme.onAction) } else { Image(systemName: "checkmark") }
                        Text(chosen.count == 1 ? "Apply 1 change" : "Apply \(chosen.count) changes")
                    }
                    .font(.geist(.subheadline).weight(.semibold))
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.action)
                .foregroundStyle(Theme.onAction)
                .disabled(chosen.isEmpty || applying)
            }
        }
        .padding(.leading, 36)
    }
}
