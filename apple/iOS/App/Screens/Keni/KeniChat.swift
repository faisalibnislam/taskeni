import SwiftUI
import TaskeniKit

/// Keni AI (features/assistant/AssistantPanel.jsx): a sheet on phones, docked beside the page on
/// wide windows, where it can expand. Nothing changes until Apply.
struct KeniChat: View {
    /// How the shell shows the panel: a sheet on phones; beside or floating over the page, or filling
    /// it, on wider windows (features/assistant/dock.js).
    var mode: KeniPanel.Mode = .sheet
    var setExpanded: (Bool) -> Void = { _ in }
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var full = false

    var body: some View {
        let session = KeniSession.of(engine)
        KeniPanel(session: session, mode: mode == .sheet && full ? .full : mode,
                  expand: { if mode == .sheet { full = true } else { setExpanded(true) } },
                  collapse: { if mode == .sheet { full = false } else { setExpanded(false) } },
                  close: { router.keniOpen = false })
            .id(ObjectIdentifier(session))
            // Over a sheet, the shell's toasts are out of sight.
            .overlay(alignment: .bottom) { if mode == .sheet { ToastStack(toasts: toasts).padding(.bottom, 120) } }
    }
}

struct KeniPanel: View {
    enum Mode { case sheet, docked, overlay, full }
    @Bindable var session: KeniSession
    let mode: Mode
    let expand: () -> Void
    let collapse: () -> Void
    let close: () -> Void
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @State private var renaming: String?
    @State private var confirming = false
    @State private var focused = false
    @FocusState private var naming: Bool

    static let examples = ["What’s overdue for me this week?", "Move everything tagged launch to next Monday", "Set up a board for our product launch"]

    var body: some View {
        VStack(spacing: 0) {
            header
            content.frame(maxWidth: mode == .full ? 792 : .infinity, maxHeight: .infinity)
            if session.status?.configured == true {
                composer
                    .padding(.horizontal, mode == .full ? 16 : 14).padding(.top, 12).padding(.bottom, 16)
                    .frame(maxWidth: mode == .full ? 792 : .infinity).frame(maxWidth: .infinity)
                    .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
            }
        }
        .background(TK.surfaceDefault.ignoresSafeArea())
        .onAppear { KeniMotion.shared.react(.hi) }
        // "Ask Keni AI about …" in Search: the question replaces what was typed here.
        .onChange(of: WorkUI.shared.keniQuestion, initial: true) { _, q in
            guard let q else { return }
            WorkUI.shared.keniQuestion = nil
            session.question = q
            focused = true
        }
        .task { await session.loadStatus() }
        .task(id: "\(session.status?.configured == true) \(session.threadLimit)") { await session.watchThreads() }
        .task(id: "\(session.threadId ?? "") \(session.messageLimit)") { await session.watchMessages() }
    }

    // MARK: header

    private var header: some View {
        HStack(spacing: 4) {
            KeniMark(size: 22).padding(.trailing, 4)
            if renaming != nil {
                TextField("Chat name", text: Binding { renaming ?? "" } set: { renaming = $0 }).tkFont(.control(16, .regular)).focused($naming).submitLabel(.done).onSubmit(rename)
                    .modifier(TKFieldBox(focused: naming, radius: 5, padX: 12, height: 36))
                TKButton("Save", variant: .primary, size: .sm, action: rename).padding(.leading, 4)
            } else {
                Menu { chats } label: {
                    HStack(spacing: 8) {
                        Text(session.current?["title"].string ?? "New chat").lineLimit(1)
                        TKIcon("chevron-down", size: 14).foregroundStyle(TK.textSecondary)
                    }
                    .tkFont(.label).foregroundStyle(TK.textPrimary).padding(.horizontal, 8).frame(minHeight: 32).contentShape(.rect)
                }
                .buttonStyle(.plain).tkHitSlop()
                .accessibilityLabel(Text((session.current?["title"].string ?? "New chat") + ", switch chats"))
                Spacer(minLength: 0)
            }
            if mode == .docked || mode == .overlay { TKIconButton("maximize-2", label: "Expand Keni AI", size: .sm, action: expand) }
            if mode == .full { TKIconButton("minimize-2", label: "Dock Keni AI beside the page", size: .sm, action: collapse) }
            TKIconButton("settings", label: "Keni AI settings", size: .sm, action: settings)
            TKIconButton("x", label: "Close Keni AI", size: .sm, action: close)
        }
        .padding(12).frame(minHeight: 56)
        .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
    }

    @ViewBuilder private var chats: some View {
        Button("New chat", systemImage: "plus") { session.newChat(); renaming = nil; confirming = false; focused = true }
        if !session.threads.isEmpty {
            Section("Recent chats") {
                ForEach(session.threads, id: \.rowID) { t in
                    let id = t["id"].string ?? ""
                    Button { session.choose(id); confirming = false } label: {
                        Text(t["title"].string ?? "Chat")
                        Text(KeniTime.stamp(t["updatedAt"].double ?? t["createdAt"].double ?? Clock.nowMs))
                        Image(systemName: id == session.threadId ? "checkmark" : "message")
                    }
                }
                if !session.threadsDone { Button("Show more chats", systemImage: "chevron.down") { session.threadLimit += 20 } }
            }
        }
        if let c = session.current {
            Section {
                Button("Rename this chat", systemImage: "pencil") { renaming = c["title"].string ?? ""; naming = true }
                Button("Delete this chat", systemImage: "trash", role: .destructive) { confirming = true }
            }
        }
    }

    private func rename() {
        if let r = renaming { session.rename(r, toasts) }
        renaming = nil
    }

    private func settings() {
        if mode == .full { collapse() }
        if mode == .sheet { close() }
        router.go(.settings("ai"))
    }

    // MARK: conversation

    @ViewBuilder private var content: some View {
        if let status = session.status {
            if status.configured { log(status) } else {
                TKNote("Keni AI isn’t set up on this server yet.").padding(20).frame(maxHeight: .infinity, alignment: .top)
            }
        } else if let why = session.statusError {
            TKErrorState(title: "Can’t reach Keni AI", description: why, page: true, action: ("Try again", { session.statusError = nil; Task { await session.loadStatus() } }))
        } else {
            TaskSpinner(size: 18).foregroundStyle(TK.textTertiary).padding(24).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .accessibilityElement().accessibilityLabel(Text("Loading Keni AI…"))
        }
    }

    private func log(_ status: KeniStatus) -> some View {
        let empty = session.messages.isEmpty && !session.showsPending && (session.threadId == nil || session.loaded)
        return GeometryReader { g in
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 20) {
                        if confirming, let c = session.current { deleteCard(c["title"].string ?? "this chat") }
                        if !session.messagesDone { TKButton("Earlier messages", icon: "chevron-up", variant: .subtle, size: .sm) { session.messageLimit += 30 } }
                        if session.threadId != nil, !session.loaded, !session.showsPending { TaskSpinner(size: 18).foregroundStyle(TK.textTertiary).accessibilityLabel(Text("Loading the chat…")) }
                        if empty { welcome(status).frame(minHeight: g.size.height - (session.error == nil ? 24 : 120)) }
                        ForEach(Array(session.messages.enumerated()), id: \.element.id) { i, m in
                            if i == 0 || !KeniTime.sameDay(session.messages[i - 1].at, m.at) { divider(m.at) }
                            row(m).id(m.id)
                        }
                        if session.showsPending, let p = session.pending { bubble(p.question).frame(maxWidth: .infinity, alignment: .trailing) }
                        if session.busy {
                            HStack(spacing: 8) {
                                TaskSpinner()
                                Text("Looking through the work you can see…")
                                Spacer(minLength: 0)
                                TKButton("Stop", variant: .subtle, size: .sm) { session.stop() }
                            }
                            .tkFont(.bodySm).foregroundStyle(TK.textTertiary)
                        }
                        if let e = session.error {
                            VStack(alignment: .leading, spacing: 8) { TKNote(e, warning: true); TKButton("Try again", size: .sm) { session.retry() } }
                        }
                        Color.clear.frame(height: 1).id("end").accessibilityHidden(true)
                    }
                    .padding(.horizontal, 16).padding(.top, 16).padding(.bottom, 8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                .scrollDismissesKeyboard(.interactively)
                .scrollBounceBehavior(.basedOnSize)
                .defaultScrollAnchor(.bottom, for: .initialOffset)
                .onChange(of: "\(session.messages.last?.id ?? "") \(session.showsPending) \(session.busy)") { withAnimation(TKMotion.normal) { proxy.scrollTo("end", anchor: .bottom) } }
            }
        }
    }

    private func deleteCard(_ title: String) -> some View {
        FlowRow(spacing: 8) {
            Text("Delete “\(title)”? Its messages go too.").tkFont(.bodySm).foregroundStyle(TK.textPrimary).fixedSize(horizontal: false, vertical: true)
            TKButton("Cancel", variant: .subtle, size: .sm) { confirming = false }
            TKButton("Delete chat", variant: .destructive, size: .sm) { confirming = false; session.deleteChat(toasts) }
        }
        .padding(12).frame(maxWidth: .infinity, alignment: .leading)
        .background(TK.surfaceDangerSubtle, in: .rect(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
    }

    private func welcome(_ status: KeniStatus) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            KeniMark(size: 40)
            Text("Ask Keni AI about your work").tkFont(TKType.h3.with(tracking: -0.02)).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
            Text("Ask about the work you can see, or describe a change to tasks, boards, lists, or rules. Nothing changes until you click Apply.")
                .tkFont(.bodySm).foregroundStyle(TK.textSecondary)
            if status.ready {
                VStack(spacing: 8) {
                    ForEach(Self.examples, id: \.self) { x in
                        Button { session.question = x; focused = true } label: {
                            Text(x).tkFont(.bodySm).foregroundStyle(TK.textSecondary).multilineTextAlignment(.leading)
                                .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                                .background(TK.surfaceSubtle, in: .rect(cornerRadius: 4))
                                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TK.borderSubtle, lineWidth: 1)).contentShape(.rect)
                        }
                        .buttonStyle(.plain).tkHitSlop()
                    }
                }
                .padding(.top, 4)
            }
        }
        .fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4).padding(.vertical, 8)
    }

    private func divider(_ at: Double) -> some View {
        HStack(spacing: 12) {
            Rectangle().fill(TK.borderSubtle).frame(height: 1)
            Text(KeniTime.divider(at)).tkFont(.meta).foregroundStyle(TK.textTertiary).fixedSize()
            Rectangle().fill(TK.borderSubtle).frame(height: 1)
        }
        .accessibilityElement(children: .combine)
    }

    private func bubble(_ text: String) -> some View {
        Text(text).tkFont(.bodySm).foregroundStyle(TK.textPrimary).textSelection(.enabled)
            .padding(.horizontal, 12).padding(.vertical, 8).background(TK.surfaceMuted, in: .rect(cornerRadius: 6))
            .accessibilityLabel(Text("You asked: " + text))
    }

    private func row(_ m: KeniSession.Message) -> some View {
        let time = Text(KeniTime.message(m.at)).tkFont(.meta).foregroundStyle(TK.textTertiary).fixedSize().padding(.top, m.mine ? 8 : 0)
        return HStack(alignment: .top, spacing: 8) {
            if m.mine {
                Spacer(minLength: 24)
                time
                bubble(m.text)
            } else {
                KeniAnswer(session: session, m: m, onOpen: { if mode == .sheet { close() } else if mode == .full { collapse() } }).frame(maxWidth: .infinity, alignment: .leading)
                time
            }
        }
        .contextMenu { Button("Copy", systemImage: "doc.on.doc") { UIPasteboard.general.string = m.text; toasts.push(Toast(title: "Copied")) } }
    }

    // MARK: composer

    @ViewBuilder private var composer: some View {
        if let status = session.status {
            if !status.enabled {
                VStack(alignment: .leading, spacing: 12) {
                    TKNote("Keni AI is off for this workspace. While it’s off, nothing from this workspace is sent anywhere. "
                           + (status.canManage ? "You can turn it on in Settings → Keni AI." : "An owner or admin can turn it on in Settings → Keni AI."))
                    if status.canManage { TKButton("Open workspace settings", iconRight: "arrow-right", size: .sm, action: settings) }
                }
            } else if status.exhausted {
                // Topping up happens outside the app (App Store rule), so this only says when credits return.
                TKNote("This workspace has used its Keni AI credits for the month. The allowance renews on the 1st.", warning: true)
            } else {
                let blank = session.question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                VStack(alignment: .leading, spacing: 8) {
                    TaskTextArea(placeholder: "Ask Keni AI, or describe a change…", text: $session.question, focused: $focused, rows: 2,
                                 accessibility: "Ask Keni AI about your work, or describe a change", returnSubmits: true, onSubmit: send)
                    HStack(spacing: 8) {
                        Text("Enter to ask · Shift+Enter for a new line").tkFont(.meta).foregroundStyle(TK.textTertiary).fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        TKButton(session.busy ? "Thinking…" : "Ask", icon: "keni-ai", variant: .primary, size: .sm, action: send).disabled(session.busy || blank)
                    }
                }
            }
        }
    }

    private func send() { session.ask() }
}

/// One answer: the text, proposed changes to tick and apply, what happened to earlier ones, share
/// links, Undo, and what was left out.
private struct KeniAnswer: View {
    let session: KeniSession
    let m: KeniSession.Message
    let onOpen: () -> Void
    @Environment(Toasts.self) private var toasts

    private static let tags: [String: (tone: String, label: String)] = ["applied": ("leaf", "Applied"), "undone": ("gray", "Undone"), "dismissed": ("gray", "Not applied"),
                                                                        "skipped": ("amber", "Skipped"), "failed": ("danger", "Failed")]

    var body: some View {
        let proposed = m.proposed, done = m.changes.indices.filter { !proposed.contains($0) }
        VStack(alignment: .leading, spacing: 12) {
            if !m.text.isEmpty { TaskMarkdownView(text: m.text, onOpen: onOpen).textSelection(.enabled) }
            if !proposed.isEmpty { offer(proposed) }
            if !done.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(done, id: \.self) { i in
                        let c = m.changes[i], state = c.string("state"), tag = Self.tags[state] ?? ("gray", "Not applied")
                        HStack(alignment: .top, spacing: 8) {
                            TKTag(text: tag.label, tone: tag.tone, size: .sm).fixedSize().padding(.top, 1)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(c.string("line")).tkFont(.bodySm).foregroundStyle(state == "applied" ? TK.textPrimary : TK.textSecondary)
                                if let n = c.str("stateNote"), !n.isEmpty { Text(n).tkFont(.meta).foregroundStyle(TK.textTertiary) }
                            }
                            .fixedSize(horizontal: false, vertical: true)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
            ForEach(session.links[m.id] ?? [], id: \.index) { l in
                TKSecretBox(value: l.url) { toasts.push(Toast(tone: .success, title: "Link copied")) }
            }
            if session.canUndo(m) { TKButton("Undo these changes", size: .sm) { session.undo(m, toasts) } }
            if !m.dropped.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Left out").tkFont(.label).foregroundStyle(TK.textSecondary).padding(.bottom, 4)
                    ForEach(Array(m.dropped.enumerated()), id: \.offset) { _, d in
                        HStack(alignment: .firstTextBaseline, spacing: 8) { Text("•"); Text(d).fixedSize(horizontal: false, vertical: true) }
                            .tkFont(.bodySm).foregroundStyle(TK.textTertiary)
                    }
                }
            }
            if let n = m.note { Text(n).tkFont(.meta).foregroundStyle(TK.textTertiary).fixedSize(horizontal: false, vertical: true) }
            if let c = m.credits { Text("Used \(Self.credits(c)).").tkFont(.meta).foregroundStyle(TK.textTertiary) }
        }
    }

    static func credits(_ n: Double) -> String {
        n < 0.1 ? "less than 0.1 Keni AI credits" : TaskOps.text(.number((n * 10).rounded() / 10)) + (n == 1 ? " Keni AI credit" : " Keni AI credits")
    }

    private func offer(_ proposed: [Int]) -> some View {
        let on = session.chosen(m).intersection(proposed), fixed = on.count { !KeniApply.coversUndo(m.changes[$0]) }, applying = session.applying == m.id
        return VStack(alignment: .leading, spacing: 8) {
            Text("Proposed changes").tkFont(.label).foregroundStyle(TK.textSecondary)
            VStack(alignment: .leading, spacing: 8) {
                ForEach(proposed, id: \.self) { i in
                    let c = m.changes[i]
                    TaskCheck(label: c.string("line"), description: c.str("warn") ?? (KeniApply.coversUndo(c) ? nil : "Undo doesn’t cover this."), checked: on.contains(i)) { session.toggle(m, i) }
                        .frame(minHeight: 28)
                }
            }
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(TK.surfaceSubtle, in: .rect(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
            Text("Nothing changes until you click Apply. "
                 + (fixed == 0 ? "One Undo reverts the whole batch." : fixed == on.count ? "Undo doesn’t cover these." : "One Undo reverts the rest of the batch."))
                .tkFont(.meta).foregroundStyle(TK.textTertiary).fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                TKButton("Discard", variant: .subtle, size: .sm) { session.discard(m, toasts) }.disabled(applying)
                TKButton(on.count == 1 ? "Apply 1 change" : "Apply \(on.count) changes", icon: "check", variant: .primary, size: .sm, loading: applying) { session.apply(m, toasts) }.disabled(on.isEmpty)
            }
        }
    }
}
