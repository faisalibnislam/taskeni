import Network
import SwiftUI
import TaskeniKit

/// Keni AI in the window's trailing panel (⌘J): a chat about the work you can see. Answers may
/// propose changes, applied only with Apply (and undone together). Chats are saved per workspace;
/// the title menu switches, renames and deletes them. Return sends, ⇧Return starts a new line.
/// Ported from the iPhone/iPad `KeniView` and reshaped for a panel-width column.
struct KeniView: View {
    var question: String?
    @Environment(Router.self) private var router
    @State private var store = KeniStore()
    @State private var asked: String?
    @State private var renaming = false
    @State private var renameText = ""
    @State private var confirmDelete = false
    @FocusState private var composerFocused: Bool
    private var network: KeniNetwork { .shared }

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            if store.status?.configured == true {
                Divider()
                composerArea
            }
        }
        .background(Palette.background)
        .task { await start() }
        .onChange(of: question) { Task { await askQuestion() } }
        .debugModal(delay: 1.5) { name in
            if name == "keni.rename" { renaming = true }
            if name == "keni.delete" { confirmDelete = true }
        }
        .sheet(isPresented: $renaming) {
            TextEntrySheet(title: String(localized: "Rename This Chat"), text: renameText, identifier: "keni.rename") { name in
                Task { await store.rename(name) }
            }
        }
        .confirmationDialog(String(localized: "Delete “\(store.current?.title ?? "")”?"), isPresented: $confirmDelete, titleVisibility: .visible) {
            Button("Delete Chat", role: .destructive) { Task { await KeniActions.deleteCurrent(store) } }
        } message: {
            Text("Its messages go too.")
        }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("keni.panel")
        .focusedSceneValue(\.keniActions, KeniCommandActions(
            canStartNew: store.threadId != nil && !store.busy && store.status?.ready == true,
            hasChat: store.threadId != nil && !store.busy,
            newChat: {
                Task { await KeniActions.open(store, nil) }
                composerFocused = true
            },
            rename: { renameText = store.current?.title ?? ""; renaming = true },
            delete: { confirmDelete = true }
        ))
    }

    private func start() async {
        await KeniActions.start(store)
        await askQuestion()
        if store.status?.ready == true { composerFocused = true }
    }

    /// "Catch me up" and Search's "Ask Keni AI" open Keni with a question: sent once.
    private func askQuestion() async {
        guard let question, !question.isEmpty, asked != question, store.status?.ready == true else { return }
        asked = question
        await KeniActions.ask(store, question)
    }

    // MARK: header

    private var header: some View {
        HStack(spacing: 6) {
            Menu {
                chatMenu
            } label: {
                HStack(spacing: 6) {
                    KeniMark(size: 18)
                    Text(store.current?.title ?? String(localized: "Keni AI"))
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(1)
                }
            }
            .menuStyle(.borderlessButton)
            .menuIndicator(.visible)
            .fixedSize(horizontal: false, vertical: true)
            .disabled(store.status?.configured != true || store.busy)
            .help("Switch Chats")
            .accessibilityLabel(String(localized: "\(store.current?.title ?? String(localized: "Keni AI")), switch chats"))
            .accessibilityIdentifier("keni.chats")
            Spacer(minLength: 4)
            Button {
                Task { await KeniActions.open(store, nil) }
                composerFocused = true
            } label: {
                Label("New Chat", lucide: "plus")
            }
            .disabled(store.threadId == nil || store.busy || store.status?.ready != true)
            .help("New Chat")
            .accessibilityIdentifier("keni.newChat")
            Button { router.toggleAssistant() } label: { Label("Close Keni AI", lucide: "x") }
                .help("Close Keni AI (⌘J)")
                .accessibilityIdentifier("keni.close")
        }
        .labelStyle(.iconOnly)
        .buttonStyle(.borderless)
        .foregroundStyle(Palette.secondary)
        .padding(.horizontal, 12)
        .frame(minHeight: 40)
    }

    @ViewBuilder private var chatMenu: some View {
        Button { Task { await KeniActions.open(store, nil) } } label: { Label("New Chat", lucide: "plus") }
        Section("Recent Chats") {
            ForEach(store.threads) { t in
                Toggle(isOn: Binding(get: { t.id == store.threadId }, set: { _ in Task { await KeniActions.open(store, t.id) } })) {
                    Text(t.title)
                    Text(KeniTime.date(t.updatedAt).map(KeniTime.short) ?? "")
                }
            }
            if store.threadsCursor != nil {
                Button("Show More Chats") { Task { await store.loadThreads(more: true) } }
            }
        }
        if store.threadId != nil {
            Section {
                Button { renameText = store.current?.title ?? ""; renaming = true } label: { Label("Rename This Chat…", lucide: "pencil") }
                Button(role: .destructive) { confirmDelete = true } label: { Label("Delete This Chat…", lucide: "trash") }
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
                Button("Try Again") { Task { await KeniActions.start(store) } }
            }
        } else {
            ProgressView()
        }
    }

    // MARK: composer

    @ViewBuilder private var composerArea: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let status = store.status, !status.enabled {
                Text(status.canManage ? "Keni AI is off for this workspace. While it's off, nothing from this workspace is sent anywhere."
                                      : "Keni AI is off for this workspace. While it's off, nothing from this workspace is sent anywhere. An owner or admin can turn it on.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
                if status.canManage {
                    Button("Turn On Keni AI") { Task { await store.turnOn() } }
                        .buttonStyle(.prominent)
                        .accessibilityIdentifier("keni.turnOn")
                }
            } else if store.status?.exhausted == true {
                Label("This workspace has used its Keni AI credits for the month. They renew on the 1st.", lucide: "triangle-alert")
                    .font(.subheadline)
                    .foregroundStyle(Palette.warning)
                    .fixedSize(horizontal: false, vertical: true)
            } else {
                if !network.online {
                    Label("You're offline. Keni AI needs a connection.", lucide: "cloud-off")
                        .font(.subheadline)
                        .foregroundStyle(Palette.warning)
                }
                composer
                Text("Keni can get things wrong. Check before you apply.")
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
    }

    private var canSend: Bool {
        !store.draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !store.busy && network.online
    }

    private var composer: some View {
        HStack(alignment: .bottom, spacing: 6) {
            TextField("Ask Keni AI…", text: $store.draft, axis: .vertical)
                .textFieldStyle(.plain)
                .lineLimit(1...8)
                .focused($composerFocused)
                .onKeyPress(.return, phases: .down) { press in
                    // ⇧Return (or ⌥Return) starts a new line; Return alone sends.
                    if press.modifiers.contains(.shift) || press.modifiers.contains(.option) {
                        store.draft += "\n"
                        return .handled
                    }
                    send()
                    return .handled
                }
                .onSubmit(send)
                .padding(.vertical, 7)
                .padding(.leading, 10)
                .accessibilityLabel("Ask Keni AI about your work, or describe a change")
                .accessibilityIdentifier("keni.composer")
            Button(action: send) {
                Group {
                    if store.busy {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(lucide: "arrow-up", size: 14, weight: 2.4)
                    }
                }
                .frame(width: 24, height: 24)
                .foregroundStyle(Palette.onAccent)
                .background(Palette.accent.opacity(canSend || store.busy ? 1 : 0.3), in: Circle())
                .contentShape(Circle())
            }
            .buttonStyle(.plain)
            .disabled(!canSend)
            .help("Ask (Return)")
            .accessibilityLabel("Ask")
            .accessibilityIdentifier("keni.send")
            .padding(.trailing, 5)
            .padding(.bottom, 4)
        }
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(composerFocused ? Palette.accent.opacity(0.5) : Palette.separator, lineWidth: composerFocused ? 1 : 0.5)
        }
    }

    private func send() {
        guard canSend else { return }
        Task { await KeniActions.ask(store, nil) }
    }
}

// MARK: - Conversation

private struct KeniConversation: View {
    let store: KeniStore
    let focusComposer: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var showWelcome: Bool { store.pending == nil && store.messages.isEmpty && !store.loadingMessages }

    /// An arriving answer rises a few points into place; with Reduce Motion it only fades.
    private var answerArrives: AnyTransition { reduce ? .opacity : .opacity.combined(with: .offset(y: 6)) }

    var body: some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if showWelcome {
                        KeniWelcome(ready: store.status?.ready == true) { prompt in
                            store.draft = prompt
                            focusComposer()
                        }
                    } else {
                        if store.messagesCursor != nil {
                            Button { Task { await store.loadMessages(earlier: true) } } label: {
                                Label("Earlier Messages", lucide: "chevron-up").font(.subheadline)
                            }
                            .buttonStyle(.borderless)
                            .frame(maxWidth: .infinity)
                        }
                        // Each row carries the day of the message before it, so no row reads the
                        // store by index (New Chat empties the list while rows still update).
                        ForEach(KeniRow.rows(store.messages)) { row in
                            let m = row.message
                            let day = KeniTime.date(m.createdAt).map(KeniTime.day)
                            if let day, day != row.dayBefore {
                                Text(day).font(.subheadline.weight(.medium)).foregroundStyle(Palette.secondary)
                                    .frame(maxWidth: .infinity).padding(.top, 2)
                                    .accessibilityAddTraits(.isHeader)
                            }
                            if m.isUser {
                                // The saved question takes the pending bubble's place without a flicker.
                                KeniUserBubble(text: m.text, at: m.createdAt)
                                    .transition(.identity)
                            } else {
                                KeniAnswer(store: store, message: m)
                                    .transition(answerArrives)
                            }
                        }
                        if let q = store.pending {
                            KeniUserBubble(text: q, at: nil)
                                .transition(.identity)
                            KeniThinking()
                                .transition(.opacity)
                        }
                        if let e = store.error {
                            Label(e, lucide: "triangle-alert")
                                .font(.subheadline)
                                .foregroundStyle(Palette.warning)
                                .padding(10)
                                .background(Palette.warningFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                                .transition(.opacity)
                        }
                    }
                    Color.clear.frame(height: 1).id("bottom")
                }
                .padding(14)
            }
            .defaultScrollAnchor(.bottom)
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
        VStack(alignment: .leading, spacing: 12) {
            KeniMark(size: 40)
            Text("Hi, I'm Keni AI").font(.taskTitle).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            Text("Ask about the work you can see, or describe a change, and I'll propose it. Nothing changes until you click Apply.")
                .font(.body).foregroundStyle(Palette.ink)
                .fixedSize(horizontal: false, vertical: true)
            Text("Keni AI sends your question and the work it needs, only what you can see, to a third-party model provider.")
                .font(.subheadline).foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Link(destination: URL(string: "https://taskeni.app/help/ai/what-data-ai-helpers-send")!) {
                Label("How Keni AI Uses Your Data", lucide: "arrow-up-right").font(.subheadline.weight(.medium))
            }
            .tint(Palette.info)
            .help("Opens taskeni.app")
            if ready {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(KeniText.examples, id: \.self) { e in
                        Button { pick(e) } label: {
                            Text(e).font(.subheadline).multilineTextAlignment(.leading)
                                .foregroundStyle(Palette.ink)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(.horizontal, 10).padding(.vertical, 7)
                                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                                .overlay { RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(Palette.separator, lineWidth: 0.5) }
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityHint("Puts this question in the composer")
                    }
                }
                .padding(.top, 4)
                .accessibilityElement(children: .contain)
                .accessibilityIdentifier("keni.prompts")
            }
        }
        .padding(.top, 12)
    }
}

private struct KeniUserBubble: View {
    let text: String
    let at: Double?

    var body: some View {
        HStack {
            Spacer(minLength: 36)
            Text(text)
                .font(.body)
                .foregroundStyle(Palette.ink)
                .textSelection(.enabled)
                .padding(.horizontal, 12)
                .padding(.vertical, 8)
                .background(Palette.surface, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(Palette.separator, lineWidth: 0.5) }
                .contextMenu {
                    Button { Clipboard.copy(text) } label: { Label("Copy", lucide: "copy") }
                    if let d = at.flatMap(KeniTime.date) { Text("Sent \(KeniTime.day(d)), \(KeniTime.time(d))") }
                }
                // On the text itself, not a container element that ignores its children: such
                // a container, removed while answering, crashed macOS accessibility (recursion).
                .accessibilityLabel(String(localized: "You asked: \(text)"))
                .accessibilityHint(at.flatMap(KeniTime.date).map { String(localized: "Sent \(KeniTime.day($0)), \(KeniTime.time($0))") } ?? "")
        }
    }
}

private struct KeniThinking: View {
    @Environment(\.accessibilityReduceMotion) private var reduce
    var body: some View {
        HStack(spacing: 8) {
            // Pulses while Keni works; with Reduce Motion it holds still.
            if reduce {
                KeniMark(size: 18)
            } else {
                KeniMark(size: 18)
                    .phaseAnimator([1.0, 0.4]) { v, p in v.opacity(p) } animation: { _ in Motion.pulse }
            }
            Text("Looking through the work you can see…").font(.subheadline).foregroundStyle(Palette.secondary)
                .accessibilityAddTraits(.updatesFrequently)
                .accessibilityIdentifier("keni.thinking")
        }
    }
}

// MARK: - An answer

private struct KeniAnswer: View {
    let store: KeniStore
    let message: KeniMessage

    var body: some View {
        let m = message
        HStack(alignment: .top, spacing: 8) {
            KeniMark(size: 18).padding(.top, 1)
            VStack(alignment: .leading, spacing: 10) {
                MarkdownText(m.text)
                    .contextMenu {
                        Button { Clipboard.copy(m.text) } label: { Label("Copy", lucide: "copy") }
                        if let d = KeniTime.date(m.createdAt) { Text("Sent \(KeniTime.day(d)), \(KeniTime.time(d))") }
                    }
                    .accessibilityLabel(String(localized: "Keni: \(String(MarkdownText.render(m.text).characters))"))
                if !m.proposedIndexes.isEmpty { KeniProposed(store: store, message: m) }
                let resolved = m.changes.indices.filter { !m.changes[$0].isProposed }
                if !resolved.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        ForEach(resolved, id: \.self) { i in
                            let c = m.changes[i]
                            let tag = KeniText.stateTag(c.state)
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                LabelChip(name: String(localized: String.LocalizationValue(tag.label)), tone: tag.tone)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(c.line).font(.subheadline).foregroundStyle(Palette.ink)
                                    if let n = c.stateNote { Text(n).font(.subheadline).foregroundStyle(Palette.secondary) }
                                }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                if let links = store.links[m.id] {
                    ForEach(links, id: \.index) { l in
                        HStack {
                            Text(l.url.absoluteString).font(.subheadline.monospaced()).lineLimit(1).truncationMode(.middle)
                            Spacer()
                            Button {
                                Clipboard.copy(l.url)
                                AppState.shared.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
                            } label: { Label("Copy", lucide: "copy") }
                        }
                        .padding(8)
                        .background(Palette.raised, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }
                if store.canUndo(m) {
                    Button { Task { await KeniActions.undo(store, m.id) } } label: {
                        Label("Undo These Changes", lucide: "rotate-ccw")
                    }
                    .accessibilityIdentifier("keni.undo")
                }
                if !m.dropped.isEmpty {
                    VStack(alignment: .leading, spacing: 3) {
                        Text("Left out").font(.subheadline.weight(.medium)).foregroundStyle(Palette.secondary)
                        ForEach(m.dropped, id: \.self) { Text("• \($0)").font(.subheadline).foregroundStyle(Palette.secondary) }
                    }
                }
                if let note = m.note { Text(note).font(.subheadline).foregroundStyle(Palette.secondary) }
                if let c = m.credits { Text("Used \(KeniText.credits(c)).").font(.subheadline).foregroundStyle(Palette.tertiary) }
            }
        }
    }
}

/// The changes an answer proposes: tick the ones you want (ticking one ticks what it needs), then
/// Apply or Discard.
private struct KeniProposed: View {
    let store: KeniStore
    let message: KeniMessage

    var body: some View {
        let m = message
        let chosen = store.chosen(m).intersection(m.proposedIndexes)
        let applying = store.applying == m.id
        let notUndoable = chosen.filter { !m.changes[$0].coversUndo }.count
        VStack(alignment: .leading, spacing: 6) {
            Text("Proposed Changes").font(.subheadline.weight(.medium)).foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            ForEach(m.proposedIndexes, id: \.self) { i in
                let c = m.changes[i]
                Toggle(isOn: Binding(get: { chosen.contains(i) }, set: { _ in store.toggle(m, i) })) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(c.line).font(.subheadline).foregroundStyle(Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                        if let w = c.warn {
                            Text(w).font(.subheadline).foregroundStyle(Palette.warning)
                        } else if !c.coversUndo {
                            Text("Undo doesn't cover this.").font(.subheadline).foregroundStyle(Palette.secondary)
                        }
                    }
                }
                .toggleStyle(.checkbox)
                .disabled(applying)
                .accessibilityIdentifier("keni.change.\(i)")
            }
            Text(String(localized: "Nothing changes until you click Apply. ") + (notUndoable == 0 ? String(localized: "One Undo reverts the whole batch.")
                    : notUndoable == chosen.count ? String(localized: "Undo doesn't cover these.") : String(localized: "One Undo reverts the rest of the batch.")))
                .font(.subheadline)
                .foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                Button("Discard") { Task { await KeniActions.discard(store, m) } }
                    .disabled(applying)
                    .accessibilityIdentifier("keni.discard")
                Button { Task { await KeniActions.apply(store, m) } } label: {
                    HStack(spacing: 5) {
                        if applying { ProgressView().controlSize(.mini) }
                        Text(chosen.count == 1 ? String(localized: "Apply 1 Change") : String(localized: "Apply \(chosen.count) Changes"))
                    }
                }
                .buttonStyle(.prominent)
                .disabled(chosen.isEmpty || applying)
                .accessibilityIdentifier("keni.apply")
            }
            .padding(.top, 2)
        }
        .padding(12)
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous).strokeBorder(Palette.separator, lineWidth: 0.5) }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("keni.proposed")
    }
}

// MARK: - Actions and connectivity

/// Keni AI's actions: the store's, or the sample conversation's on `--demo-data`.
@MainActor
enum KeniActions {
    static func start(_ store: KeniStore) async {
        #if DEBUG
        if AppState.shared.isDemo { if store.status == nil { MacKeniDemo.load(store) }; return }
        #endif
        await store.start()
    }

    static func ask(_ store: KeniStore, _ text: String?) async {
        let q = (text ?? store.draft).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty, !store.busy else { return }
        #if DEBUG
        if AppState.shared.isDemo { await MacKeniDemo.ask(store, q); return }
        #endif
        await store.ask(q)
    }

    static func open(_ store: KeniStore, _ id: String?) async {
        #if DEBUG
        if AppState.shared.isDemo { MacKeniDemo.open(store, id); return }
        #endif
        await store.open(id)
    }

    static func apply(_ store: KeniStore, _ m: KeniMessage) async {
        #if DEBUG
        if AppState.shared.isDemo { await MacKeniDemo.apply(store, m); return }
        #endif
        await store.apply(m)
    }

    static func discard(_ store: KeniStore, _ m: KeniMessage) async {
        #if DEBUG
        if AppState.shared.isDemo { MacKeniDemo.discard(store, m); return }
        #endif
        await store.discard(m)
    }

    static func undo(_ store: KeniStore, _ id: String) async {
        #if DEBUG
        if AppState.shared.isDemo { await MacKeniDemo.undo(store, id); return }
        #endif
        await store.undoLast(id)
    }

    static func deleteCurrent(_ store: KeniStore) async {
        #if DEBUG
        if AppState.shared.isDemo { MacKeniDemo.open(store, nil); return }
        #endif
        await store.deleteCurrent()
    }
}

/// Whether the Mac has a connection (Keni AI can't answer offline).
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

// MARK: - Menu bar

/// What the Keni AI menu items act on: the open panel's chat (`focusedSceneValue`).
struct KeniCommandActions {
    var canStartNew = false
    var hasChat = false
    var newChat: () -> Void = {}
    var rename: () -> Void = {}
    var delete: () -> Void = {}
}

extension FocusedValues {
    @Entry var keniActions: KeniCommandActions?
}

/// Keni AI's chat commands in the File menu, after New Tab, so they're in the menu bar (Show Keni
/// AI, ⌘J, is the shell's). Add to the scene with `.commands { KeniCommands() }`.
struct KeniCommands: Commands {
    @FocusedValue(\.keniActions) private var actions

    var body: some Commands {
        CommandGroup(after: .newItem) {
            let a = actions ?? KeniCommandActions()
            Button("New Keni AI Chat") { a.newChat() }
                .keyboardShortcut("n", modifiers: [.command, .option])
                .disabled(!a.canStartNew)
            Button("Rename Keni AI Chat…") { a.rename() }
                .disabled(!a.hasChat)
            Button("Delete Keni AI Chat…") { a.delete() }
                .disabled(!a.hasChat)
        }
    }
}
