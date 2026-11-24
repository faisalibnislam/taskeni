import Network
import SwiftUI
import TaskeniKit

/// Keni AI: a chat about the work you can see. Answers may propose changes, applied only when you
/// tap Apply (and undone together). Chats are saved per workspace. A sheet on iPhone and an
/// inspector beside the page on iPad, so it brings its own navigation bar and close button.
struct KeniView: View {
    var question: String? = nil
    /// As a sheet (iPhone) it shows toasts under its own bar; in the iPad inspector the page
    /// beside it does.
    var hostsToasts = false
    @State private var store = KeniStore()
    @State private var asked = false
    @State private var renaming = false
    @State private var renameText = ""
    @State private var confirmDelete = false
    @FocusState private var composerFocused: Bool
    private var network: KeniNetwork { .shared }

    var body: some View {
        NavigationStack {
            content
                .background(Palette.background)
                .toastHost(hostsToasts)
                .navigationTitle(store.current?.title ?? String(localized: "Keni AI"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbarTitleMenu { if store.status?.configured == true && !store.busy { chatMenu } }
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .close) { AppState.shared.router.showAssistant = false }
                            .accessibilityLabel("Close Keni AI")
                            .accessibilityIdentifier("keni.close")
                    }
                    ToolbarItem(placement: .primaryAction) {
                        Button {
                            Task { await KeniActions.open(store, nil) }
                            composerFocused = true
                        } label: {
                            Label("New Chat", lucide: "plus")
                        }
                        .disabled(store.threadId == nil || store.busy || store.status?.ready != true)
                        .accessibilityIdentifier("keni.newChat")
                    }
                }
                .safeAreaBar(edge: .bottom) {
                    if store.status?.configured == true { composerArea }
                }
        }
        .task { await start() }
        .alert("Rename This Chat", isPresented: $renaming) {
            TextField("Name", text: $renameText)
            Button("Cancel", role: .cancel) {}
            Button("Save") { Task { await store.rename(renameText) } }
                .disabled(renameText.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .confirmationDialog(String(localized: "Delete “\(store.current?.title ?? "")”?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Chat", role: .destructive) { Task { await KeniActions.deleteCurrent(store) } }
        } message: {
            Text("Its messages go too.")
        }
    }

    private func start() async {
        await KeniActions.start(store)
        // "Catch me up" and Search's "Ask Keni AI" open Keni with a question: sent once.
        if let question, !question.isEmpty, !asked, store.status?.ready == true {
            asked = true
            await KeniActions.ask(store, question)
        }
    }

    // MARK: chats

    @ViewBuilder private var chatMenu: some View {
        Button { Task { await KeniActions.open(store, nil) } } label: { Label("New Chat", lucide: "plus") }
        Section("Recent Chats") {
            ForEach(store.threads) { t in
                Button { Task { await KeniActions.open(store, t.id) } } label: {
                    if t.id == store.threadId {
                        Label(t.title, lucide: "check")
                    } else {
                        Text(t.title)
                    }
                    Text(KeniTime.date(t.updatedAt).map(KeniTime.short) ?? "")
                }
            }
            if store.threadsCursor != nil {
                Button("Show More Chats") { Task { await store.loadThreads(more: true) } }
            }
        }
        if store.threadId != nil {
            Section {
                Button { renameText = store.current?.title ?? ""; renaming = true } label: { Label("Rename This Chat", lucide: "pencil") }
                Button(role: .destructive) { confirmDelete = true } label: { Label("Delete This Chat", lucide: "trash") }
            }
        }
    }

    // MARK: content

    @ViewBuilder private var content: some View {
        if let status = store.status {
            if status.configured {
                KeniConversation(store: store, focusComposer: { composerFocused = true })
            } else {
                EmptyState(String(localized: "Keni AI Isn't Available Yet"), icon: "keni-ai", message: String(localized: "Keni AI isn't set up on this server yet."))
            }
        } else if let error = store.statusError {
            EmptyState(String(localized: "Couldn't Open Keni AI"), icon: "cloud-off", message: error) {
                Button("Try Again") { Task { await KeniActions.start(store) } }.buttonStyle(.bordered)
            }
        } else {
            ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    // MARK: composer

    @ViewBuilder private var composerArea: some View {
        VStack(spacing: 6) {
            if let status = store.status, !status.enabled {
                VStack(alignment: .leading, spacing: 10) {
                    Text(status.canManage ? "Keni AI is off for this workspace. While it's off, nothing from this workspace is sent anywhere."
                                          : "Keni AI is off for this workspace. While it's off, nothing from this workspace is sent anywhere. An owner or admin can turn it on.")
                    if status.canManage {
                        Button { Task { await store.turnOn() } } label: { Text("Turn On Keni AI").frame(minHeight: 32) }
                            .buttonStyle(.prominent)
                    }
                }
                .font(.subheadline)
                .foregroundStyle(Palette.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(16)
                // Notices, not controls: a plain surface, no glass.
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            } else if store.status?.exhausted == true {
                Label("This workspace has used its Keni AI credits for the month. They renew on the 1st.", lucide: "triangle-alert")
                    .font(.subheadline)
                    .foregroundStyle(Palette.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(16)
                    .background(Palette.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
            } else {
                if !network.online {
                    Label("You're offline. Keni AI needs a connection.", lucide: "cloud-off")
                        .font(.footnote)
                        .foregroundStyle(Palette.warning)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                composer
                Text("Keni can get things wrong. Check before you apply.")
                    .font(.caption)
                    .foregroundStyle(Palette.secondary)
            }
        }
        .padding(.horizontal, 12)
        .padding(.bottom, 8)
        .frame(maxWidth: 760)
        // The bar stays a bar at the largest text sizes, so the conversation keeps room.
        .dynamicTypeSize(...DynamicTypeSize.accessibility2)
    }

    private var canSend: Bool {
        !store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !store.busy && network.online
    }

    /// Matches the task page's comment composer: a glass field and a glass send button in one
    /// container (glass can't sample glass, so they share it). Only the field is interactive glass;
    /// the button's glass reacts on its own.
    private var composer: some View {
        GlassEffectContainer(spacing: 8) {
            HStack(alignment: .bottom, spacing: 8) {
                TextField("Ask Keni AI…", text: $store.draft, axis: .vertical)
                    .lineLimit(1...6)
                    .focused($composerFocused)
                    .submitLabel(.send)
                    .onSubmit(send)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 11)
                    .frame(minHeight: Metrics.touch)
                    .glassEffect(.regular.interactive(), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
                    .accessibilityLabel("Ask Keni AI about your work, or describe a change")
                    .accessibilityIdentifier("keni.composer")
                Button(action: send) {
                    Group {
                        if store.busy { ProgressView() } else { Image(lucide: "arrow-up", size: 20, weight: 2.25) }
                    }
                    .frame(width: 30, height: 30)
                }
                .buttonStyle(.prominentGlass)
                .buttonBorderShape(.circle)
                .tint(Palette.accent)
                .disabled(!canSend)
                .accessibilityLabel("Ask")
                .accessibilityIdentifier("keni.send")
            }
        }
    }

    private func send() {
        guard canSend else { return }
        Haptics.tap()
        Task { await KeniActions.ask(store, nil) }
    }
}

// MARK: - Conversation

private struct KeniConversation: View {
    let store: KeniStore
    let focusComposer: () -> Void

    private var showWelcome: Bool { store.pending == nil && store.messages.isEmpty && !store.loadingMessages }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                // A plain stack: a page holds 30 messages, and a lazy one anchored to the bottom
                // left the transcript blank at accessibility text sizes.
                VStack(alignment: .leading, spacing: 16) {
                    if showWelcome {
                        KeniWelcome(ready: store.status?.ready == true) { prompt in
                            store.draft = prompt
                            focusComposer()
                        }
                    } else {
                        if store.messagesCursor != nil {
                            Button { Task { await store.loadMessages(earlier: true) } } label: {
                                Label("Earlier Messages", lucide: "chevron-up").font(.subheadline).frame(maxWidth: .infinity, minHeight: Metrics.touch)
                            }
                            .buttonStyle(.borderless)
                        }
                        // Each row carries the day of the message before it, so no row reads the
                        // store by index: New Chat empties the list while SwiftUI is still updating
                        // the old rows, and `messages[i - 1]` then went out of range (a crash).
                        ForEach(KeniRow.rows(store.messages)) { row in
                            let m = row.message
                            let day = KeniTime.date(m.createdAt).map(KeniTime.day)
                            if let day, day != row.dayBefore {
                                Text(day).font(.footnote.weight(.semibold)).foregroundStyle(Palette.secondary)
                                    .frame(maxWidth: .infinity).padding(.top, 4)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            if m.isUser {
                                KeniUserBubble(text: m.text, at: m.createdAt)
                            } else {
                                KeniAnswer(store: store, message: m)
                            }
                        }
                        if let q = store.pending {
                            KeniUserBubble(text: q, at: nil)
                            KeniThinking()
                        }
                        if let e = store.error {
                            Label(e, lucide: "triangle-alert")
                                .font(.subheadline)
                                .foregroundStyle(Palette.warning)
                                .padding(12)
                                .background(Palette.warningFill, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
                .frame(maxWidth: 760)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .defaultScrollAnchor(.bottom)
            .refreshable { await store.loadMessages() }
            .onChange(of: store.messages.last?.id) { scrollDown(proxy) }
            .onChange(of: store.pending) { scrollDown(proxy) }
            .onChange(of: store.threadId) { scrollDown(proxy, animated: false) }
        }
    }

    private func scrollDown(_ proxy: ScrollViewProxy, animated: Bool = true) {
        guard !showWelcome else { return }
        if animated { Motion.perform { proxy.scrollTo("bottom", anchor: .bottom) } } else { proxy.scrollTo("bottom", anchor: .bottom) }
    }
}

private struct KeniWelcome: View {
    let ready: Bool
    let pick: (String) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            KeniMark(size: 48)
            Text("Hi, I'm Keni AI").font(.bigTitle).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            Text("Ask about the work you can see, or describe a change, and I'll propose it. Nothing changes until you tap Apply.")
                .font(.body).foregroundStyle(Palette.ink)
            Text("Keni AI sends your question and the work it needs, only what you can see, to a third-party model provider.")
                .font(.footnote).foregroundStyle(Palette.secondary)
            Link(destination: URL(string: "https://taskeni.app/help/ai/what-data-ai-helpers-send")!) {
                Label("How Keni AI Uses Your Data", lucide: "arrow-up-right").font(.footnote.weight(.medium))
            }
            .tint(Palette.info)
            .frame(minHeight: Metrics.touch)
            .accessibilityHint("Opens taskeni.app")
            if ready {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(KeniText.examples, id: \.self) { e in
                        Button { pick(e) } label: {
                            Text(e).font(.subheadline).multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
                        }
                        .buttonStyle(.bordered)
                        .buttonBorderShape(.roundedRectangle(radius: 16))
                        .accessibilityHint("Puts this question in the composer")
                    }
                }
                .padding(.top, 6)
                .accessibilityIdentifier("keni.prompts")
            }
        }
        .padding(.top, 24)
    }
}

private struct KeniUserBubble: View {
    let text: String
    let at: Double?

    var body: some View {
        HStack {
            Spacer(minLength: 48)
            Text(text)
                .font(.body)
                .foregroundStyle(Palette.ink)
                .textSelection(.enabled)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
                .contextMenu {
                    Button { UIPasteboard.general.string = text } label: { Label("Copy", lucide: "copy") }
                    if let d = at.flatMap(KeniTime.date) { Text("Sent \(KeniTime.day(d)), \(KeniTime.time(d))") }
                }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(String(localized: "You asked: \(text)"))
        .accessibilityHint(at.flatMap(KeniTime.date).map { String(localized: "Sent \(KeniTime.day($0)), \(KeniTime.time($0))") } ?? "")
    }
}

private struct KeniThinking: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        HStack(spacing: 10) {
            // Pulses while Keni works; with Reduce Motion it holds still (no animator running).
            if reduce {
                KeniMark(size: 22)
            } else {
                KeniMark(size: 22)
                    .phaseAnimator([1.0, 0.4]) { v, p in v.opacity(p) } animation: { _ in Motion.pulse }
            }
            Text("Looking through the work you can see…").font(.subheadline).foregroundStyle(Palette.secondary)
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.updatesFrequently)
    }
}

// MARK: - An answer

private struct KeniAnswer: View {
    let store: KeniStore
    let message: KeniMessage

    var body: some View {
        let m = message
        HStack(alignment: .top, spacing: 10) {
            KeniMark(size: 24).padding(.top, 2)
            VStack(alignment: .leading, spacing: 12) {
                MarkdownText(m.text)
                    .contextMenu {
                        Button { UIPasteboard.general.string = m.text } label: { Label("Copy", lucide: "copy") }
                        if let d = KeniTime.date(m.createdAt) { Text("Sent \(KeniTime.day(d)), \(KeniTime.time(d))") }
                    }
                    .accessibilityLabel(String(localized: "Keni: \(String(MarkdownText.render(m.text).characters))"))
                if !m.proposedIndexes.isEmpty { KeniProposed(store: store, message: m) }
                let resolved = m.changes.indices.filter { !m.changes[$0].isProposed }
                if !resolved.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        ForEach(resolved, id: \.self) { i in
                            let c = m.changes[i]
                            let tag = KeniText.stateTag(c.state)
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                LabelChip(name: String(localized: String.LocalizationValue(tag.label)), tone: tag.tone)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.line).font(.subheadline).foregroundStyle(Palette.ink)
                                    if let n = c.stateNote { Text(n).font(.footnote).foregroundStyle(Palette.secondary) }
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                if let links = store.links[m.id] {
                    ForEach(links, id: \.index) { l in
                        HStack {
                            Text(l.url.absoluteString).font(.footnote.monospaced()).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button {
                                UIPasteboard.general.url = l.url
                                AppState.shared.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
                            } label: { Label("Copy", lucide: "copy") }
                            .buttonStyle(.bordered)
                        }
                        .padding(10)
                        .background(Palette.raised, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                }
                if store.canUndo(m) {
                    Button { Task { await KeniActions.undo(store, m.id) } } label: {
                        Label("Undo These Changes", lucide: "rotate-ccw").font(.subheadline.weight(.medium))
                    }
                    .buttonStyle(.bordered)
                    .accessibilityIdentifier("keni.undo")
                }
                if !m.dropped.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("Left out").font(.footnote.weight(.semibold)).foregroundStyle(Palette.secondary)
                        ForEach(m.dropped, id: \.self) { Text("• \($0)").font(.footnote).foregroundStyle(Palette.secondary) }
                    }
                }
                if let note = m.note { Text(note).font(.footnote).foregroundStyle(Palette.secondary) }
                if let c = m.credits { Text("Used \(KeniText.credits(c)).").font(.caption).foregroundStyle(Palette.tertiary) }
            }
        }
    }
}

/// The changes an answer proposes: tick the ones you want, then Apply (or Discard).
private struct KeniProposed: View {
    let store: KeniStore
    let message: KeniMessage

    var body: some View {
        let m = message
        let chosen = store.chosen(m).intersection(m.proposedIndexes)
        let applying = store.applying == m.id
        let notUndoable = chosen.filter { !m.changes[$0].coversUndo }.count
        VStack(alignment: .leading, spacing: 4) {
            Text("Proposed Changes").font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
                .padding(.bottom, 4)
            ForEach(m.proposedIndexes, id: \.self) { i in
                let c = m.changes[i]
                let on = chosen.contains(i)
                Button { store.toggle(m, i) } label: {
                    HStack(alignment: .top, spacing: 10) {
                        Image(lucide: on ? "square-check" : "square", size: 22)
                            .foregroundStyle(on ? Palette.accent : Palette.tertiary)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(c.line).font(.subheadline).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                            if let w = c.warn {
                                Text(w).font(.footnote).foregroundStyle(Palette.warning)
                            } else if !c.coversUndo {
                                Text("Undo doesn't cover this.").font(.footnote).foregroundStyle(Palette.secondary)
                            }
                        }
                        Spacer(minLength: 0)
                    }
                    .padding(.vertical, 6)
                }
                .buttonStyle(.teamRow)
                .disabled(applying)
                .accessibilityAddTraits(on ? .isSelected : [])
                .accessibilityIdentifier("keni.change.\(i)")
            }
            Text(String(localized: "Nothing changes until you tap Apply. ") + (notUndoable == 0 ? String(localized: "One Undo reverts the whole batch.")
                    : notUndoable == chosen.count ? String(localized: "Undo doesn't cover these.") : String(localized: "One Undo reverts the rest of the batch.")))
                .font(.footnote)
                .foregroundStyle(Palette.secondary)
                .padding(.top, 4)
            ViewThatFits(in: .horizontal) {
                HStack { Spacer(); buttons(m, chosen: chosen.count, applying: applying) }
                VStack(alignment: .leading) { buttons(m, chosen: chosen.count, applying: applying) }
            }
            .padding(.top, 6)
        }
        .padding(14)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 22, style: .continuous))
        .containerShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
    }

    @ViewBuilder private func buttons(_ m: KeniMessage, chosen: Int, applying: Bool) -> some View {
        Button { Task { await KeniActions.discard(store, m) } } label: { Text("Discard").frame(minHeight: 32) }
            .buttonStyle(.bordered)
            .disabled(applying)
            .accessibilityIdentifier("keni.discard")
        Button { Task { await KeniActions.apply(store, m) } } label: {
            HStack(spacing: 6) {
                if applying { ProgressView().tint(Palette.onAccent) } else { Image(lucide: "check", size: 16, weight: 2.2) }
                Text(chosen == 1 ? String(localized: "Apply 1 Change") : String(localized: "Apply \(chosen) Changes"))
            }
            .frame(minHeight: 32)
        }
        .buttonStyle(.prominent)
        .disabled(chosen == 0 || applying)
        .accessibilityIdentifier("keni.apply")
    }
}

// MARK: - Actions and connectivity

/// Keni AI's actions: the store's, or the sample conversation's on `--demo-data`.
@MainActor
enum KeniActions {
    static func start(_ store: KeniStore) async {
        #if DEBUG
        if AppState.shared.isDemo { if store.status == nil { KeniDemo.load(store) }; return }
        #endif
        await store.start()
    }

    static func ask(_ store: KeniStore, _ text: String?) async {
        let q = (text ?? store.draft).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !store.busy else { return }
        #if DEBUG
        if AppState.shared.isDemo { await KeniDemo.ask(store, q); return }
        #endif
        await store.ask(q)
    }

    static func open(_ store: KeniStore, _ id: String?) async {
        #if DEBUG
        if AppState.shared.isDemo { KeniDemo.open(store, id); return }
        #endif
        await store.open(id)
    }

    static func apply(_ store: KeniStore, _ m: KeniMessage) async {
        #if DEBUG
        if AppState.shared.isDemo { await KeniDemo.apply(store, m); return }
        #endif
        await store.apply(m)
    }

    static func discard(_ store: KeniStore, _ m: KeniMessage) async {
        #if DEBUG
        if AppState.shared.isDemo { KeniDemo.discard(store, m); return }
        #endif
        await store.discard(m)
    }

    static func undo(_ store: KeniStore, _ id: String) async {
        #if DEBUG
        if AppState.shared.isDemo { await KeniDemo.undo(store, id); return }
        #endif
        await store.undoLast(id)
    }

    static func deleteCurrent(_ store: KeniStore) async {
        #if DEBUG
        if AppState.shared.isDemo { KeniDemo.open(store, nil); return }
        #endif
        await store.deleteCurrent()
    }
}

/// Whether the device has a connection (Keni AI can't answer offline).
@MainActor
@Observable
final class KeniNetwork {
    static let shared = KeniNetwork()
    private(set) var online = true
    @ObservationIgnored private let monitor = NWPathMonitor()

    private init() {
        monitor.pathUpdateHandler = { @Sendable path in
            let ok = path.status == .satisfied
            Task { @MainActor in KeniNetwork.shared.online = ok }
        }
        monitor.start(queue: DispatchQueue(label: "app.taskeni.keni.network"))
    }
}

/// A message with the day of the one before it (nil for the first).
private struct KeniRow: Identifiable {
    let message: KeniMessage
    let dayBefore: String?
    var id: KeniMessage.ID { message.id }

    static func rows(_ messages: [KeniMessage]) -> [KeniRow] {
        var out: [KeniRow] = []
        var seen = Set<KeniMessage.ID>()
        var previous: String?
        for m in messages where seen.insert(m.id).inserted {
            out.append(KeniRow(message: m, dayBefore: previous))
            previous = KeniTime.date(m.createdAt).map(KeniTime.day)
        }
        return out
    }
}
