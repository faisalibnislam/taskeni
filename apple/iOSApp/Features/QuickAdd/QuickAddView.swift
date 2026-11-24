import SwiftUI
import TaskeniKit

/// New Task: one line that the quick-add parser reads as you type (dates, times, priority, labels,
/// people, repeats, shown as chips), the board it goes on, and Add. Works offline (the task waits
/// in the queue). Presented as a sheet by the shell.
struct QuickAddView: View {
    @State private var text = ""
    @State private var boardID: String?
    @State private var keepOpen = false
    @State private var isSending = false
    @State private var error: String?
    @State private var boardLabels: [LabelTag] = []
    @State private var retryKey: (line: String, board: String, key: UUID)?
    @State private var removing: PendingTask?
    @State private var recovering: PendingTask?
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var typeSize

    private var state: AppState { AppState.shared }

    private var parsed: QuickAddResult {
        QuickAdd.parse(text, context: QuickAddContext(
            today: state.today,
            members: state.people.isEmpty ? nil : state.people.map { QuickAddMember(id: $0.id, name: $0.name, email: $0.email) },
            labels: boardLabels.isEmpty ? nil : boardLabels.map { QuickAddLabel(id: $0.id, name: $0.name) }))
    }

    private var resolvedBoard: String? { boardID ?? state.defaultBoardID }
    private var canAdd: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && resolvedBoard != nil && !isSending && state.isLinked
    }
    private var boardName: String {
        state.boards.first { $0.id == resolvedBoard }?.name ?? state.prefs.defaultBoardName ?? String(localized: "Choose a Board")
    }

    var body: some View {
        let parsed = self.parsed
        let chips = QuickAddChips.chips(parsed.tokens)
        NavigationStack {
            Form {
                Section {
                    TextField("Task", text: $text, prompt: Text("Review launch email tomorrow 3pm"), axis: .vertical)
                        .font(.taskName)
                        .lineLimit(typeSize.isAccessibilitySize ? 2...4 : 2...6)
                        .focused($focused)
                        .submitLabel(.send)
                        .onSubmit(add)
                        .accessibilityLabel("New task")
                        .accessibilityIdentifier("quickAdd.field")
                    if !parsed.tokens.isEmpty {
                        QuickAddFlow(spacing: 6) {
                            ForEach(chips, id: \.id) { chip in
                                QuickAddChip(token: chip.token)
                            }
                        }
                        .padding(.vertical, 4)
                        .accessibilityElement(children: .contain)
                        .accessibilityLabel("Understood")
                    }
                } footer: {
                    if parsed.tokens.isEmpty {
                        Text("Add details as you type: @person  #label  !priority  “tomorrow 3pm”  “every monday”")
                    }
                }
                // Outside the `if`, so the first chip's arrival and the last one's exit animate too.
                .motion(Motion.snappy, value: chips.map(\.id))
                .cellBackground()

                Section {
                    BoardMenu(boards: state.boards, selected: resolvedBoard, pick: { b in
                        Haptics.select()
                        boardID = b.id
                        state.router.quickAddBoardID = b.id
                    }) {
                        HStack(spacing: 12) {
                            if let id = resolvedBoard, let b = state.boards.first(where: { $0.id == id }) {
                                BoardTile(id: b.id, icon: b.icon, color: b.colorHex, size: 28)
                            } else {
                                Icon("columns-3", size: 22).foregroundStyle(Palette.secondary)
                            }
                            VStack(alignment: .leading, spacing: 1) {
                                Text("Board").font(.footnote).foregroundStyle(Palette.secondary)
                                Text(boardName).foregroundStyle(Palette.ink)
                            }
                            Spacer()
                            Image(lucide: "chevron-down", size: 16).foregroundStyle(Palette.tertiary)
                        }
                        .frame(minHeight: Metrics.touch)
                        .contentShape(Rectangle())
                    }
                    .accessibilityLabel("Board")
                    .accessibilityValue(boardName)
                    .accessibilityIdentifier("quickAdd.board")
                    Toggle("Add Another After This One", isOn: $keepOpen).toggleStyle(TaskeniSwitchStyle())
                        .accessibilityIdentifier("quickAdd.keepOpen")
                }
                .cellBackground()

                if let error {
                    Section {
                        Label { Text(error).foregroundStyle(Palette.danger) } icon: {
                            Icon("circle-alert", size: 18).foregroundStyle(Palette.danger)
                        }
                    }
                    .cellBackground()
                }

                if !state.pending.isEmpty {
                    Section(state.pending.count == 1 ? String(localized: "Waiting to Send 1 Task") : String(localized: "Waiting to Send \(state.pending.count) Tasks")) {
                        ForEach(state.pending) { item in
                            HomePendingRow(item: item, retry: { Task { await state.retryPending(item.id) } },
                                           recover: { recovering = item }, remove: { removing = item })
                        }
                    }
                    .cellBackground()
                }
            }
            .groupedSheet()
            .toastHost()
            .navigationTitle("New Task")
            .navigationBarTitleDisplayMode(.inline)
            .modifier(QuickAddOfflineSubtitle(offline: !state.isOnline))
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button(role: .cancel) { dismiss() }
                        .accessibilityIdentifier("quickAdd.cancel")
                }
                ToolbarItem(placement: .confirmationAction) {
                    if isSending {
                        ProgressView().accessibilityLabel("Adding")
                    } else {
                        Button("Add", role: .confirm, action: add)
                            .disabled(!canAdd)
                            .keyboardShortcut(.return, modifiers: .command)
                            .accessibilityIdentifier("quickAdd.create")
                    }
                }
            }
            .alert("Remove this task?", isPresented: Binding(get: { removing != nil }, set: { if !$0 { removing = nil } }), presenting: removing) { item in
                Button("Remove", role: .destructive) { Task { await state.removePending(item.id) } }
                Button("Cancel", role: .cancel) {}
            } message: { _ in Text("It hasn't been sent yet, so it will be lost.") }
            .alert("Send this saved task?", isPresented: Binding(get: { recovering != nil }, set: { if !$0 { recovering = nil } }), presenting: recovering) { item in
                Button("Send") { Task { await state.recoverLegacyPending(item.id) } }
                Button("Cancel", role: .cancel) {}
            } message: { _ in Text("It was saved by an older version of Taskeni. It will be added with the account you're signed in to now.") }
        }
        .presentationDetents([.medium, .large])
        .presentationSizing(.page)
        .onAppear {
            if text.isEmpty, let draft = state.router.quickAddDraft { text = draft }
            if boardID == nil { boardID = state.router.quickAddBoardID ?? state.defaultBoardID }
        }
        .onChange(of: text) { _, new in
            state.router.quickAddDraft = new.isEmpty ? nil : new
            if error != nil { error = nil }
        }
        .task {
            if state.boards.isEmpty { await state.refreshBoards() }
            if state.people.isEmpty { await state.loadPeople() }
        }
        .task {
            try? await Task.sleep(for: .milliseconds(250))
            focused = true
        }
        .task(id: resolvedBoard) {
            guard let id = resolvedBoard else { return }
            boardLabels = await state.boardDetail(id)?.labels ?? []
        }
    }

    private func add() {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canAdd, let board = resolvedBoard else { return }
        // One key per line and board, so a retry after a timeout never adds the task twice.
        let key = retryKey.flatMap { $0.line == line && $0.board == board ? $0.key : nil } ?? UUID()
        retryKey = (line, board, key)
        isSending = true
        error = nil
        Task {
            defer { isSending = false }
            do {
                let result = try await QuickAddSender.add(line, boardID: board, key: key)
                retryKey = nil
                switch result {
                case .created(let task, let note):
                    Haptics.success()
                    let added = String(localized: "Added \(task.key)")
                    state.toast = ToastMessage(text: added + (note.map { ". \($0)" } ?? ""), icon: "plus",
                                               undoTitle: String(localized: "Open"), undo: { AppState.shared.router.openTask(task.key) })
                    Platform.announce(added)
                case .queued:
                    Haptics.tap()
                    state.toast = ToastMessage(text: String(localized: "Saved offline. It'll be sent when you're back online."), icon: "cloud-off")
                }
                text = ""
                // Sent: never offer this text again as a draft (that would add it twice).
                state.router.quickAddDraft = nil
                if keepOpen { focused = true } else { dismiss() }
            } catch {
                Haptics.warning()
                self.error = state.message(for: error)
            }
        }
    }
}

/// Sends a quick-add line (or, with `--demo-data`, pretends to).
@MainActor
enum QuickAddSender {
    enum Sent {
        case created(TaskSummary, note: String?)
        case queued
    }

    static func add(_ line: String, boardID: String, key: UUID) async throws -> Sent {
        #if DEBUG
        if AppState.shared.isDemo {
            try await Task.sleep(for: .milliseconds(300))
            let title = QuickAdd.parse(line, context: QuickAddContext(today: AppState.shared.today)).title
            let task = TaskSummary(id: key.uuidString, key: "TSK-99", title: title, board: AppState.shared.boards.first { $0.id == boardID }?.name ?? "", boardId: boardID)
            return .created(task, note: nil)
        }
        #endif
        switch try await AppState.shared.add(line, boardID: boardID, clientKey: key) {
        case .created(let outcome): return .created(outcome.task, note: outcome.note)
        case .queued: return .queued
        }
    }
}

/// The parser's tokens as chips, keyed by what they say (kind and value, numbered when repeated)
/// so typing before a token doesn't make it a different chip.
enum QuickAddChips {
    static func chips(_ tokens: [QuickAddToken]) -> [(id: String, token: QuickAddToken)] {
        var seen: [String: Int] = [:]
        return tokens.map { t in
            let base = t.kind.rawValue + ":" + t.value
            seen[base, default: 0] += 1
            return (seen[base]! == 1 ? base : base + "#\(seen[base]!)", t)
        }
    }

    static func icon(_ kind: QuickAddToken.Kind) -> String {
        switch kind {
        case .date: "calendar"
        case .time: "clock"
        case .priority: "flag"
        case .label: "tag"
        case .assignee: "user"
        case .repeat: "repeat"
        }
    }

    static func spoken(_ t: QuickAddToken) -> String {
        switch t.kind {
        case .date: String(localized: "Due \(t.display)")
        case .time: String(localized: "At \(t.display)")
        case .priority: String(localized: "Priority \(t.display)")
        case .label: String(localized: "Label \(t.display)")
        case .assignee: String(localized: "Assign to \(t.display)")
        case .repeat: String(localized: "Repeats \(t.display)")
        }
    }
}

private struct QuickAddChip: View {
    let token: QuickAddToken
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let tint: (ink: Color, fill: Color) = switch token.kind {
        case .priority: (Palette.priority(token.value).ink, Palette.raised)
        case .label: (Tone.hashed(token.display).ink, Tone.hashed(token.display).fill)
        case .date, .time: (Palette.info, Palette.infoFill)
        default: (Palette.ink, Palette.raised)
        }
        HStack(spacing: 4) {
            Icon(QuickAddChips.icon(token.kind), size: 14, relativeTo: .footnote)
            Text(token.display).lineLimit(1)
        }
        .font(.footnote.weight(.medium))
        .foregroundStyle(tint.ink)
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(tint.fill, in: Capsule())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(QuickAddChips.spoken(token))
        .transition(reduce ? .opacity : .scale(scale: 0.8).combined(with: .opacity))
    }
}

/// Chips in rows that wrap (leading to trailing).
struct QuickAddFlow: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? .infinity
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.init(width: width, height: nil))
            if x > 0, x + size.width > width { y += row + spacing; x = 0; row = 0 }
            x += size.width + spacing
            row = max(row, size.height)
            widest = max(widest, x - spacing)
        }
        return CGSize(width: proposal.width ?? widest, height: y + row)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.init(width: bounds.width, height: nil))
            if x > 0, x + size.width > bounds.width { y += row + spacing; x = 0; row = 0 }
            s.place(at: CGPoint(x: bounds.minX + x, y: bounds.minY + y), proposal: .init(size))
            x += size.width + spacing
            row = max(row, size.height)
        }
    }
}

/// "Offline · sends when you're back online" under the title, only while offline.
private struct QuickAddOfflineSubtitle: ViewModifier {
    let offline: Bool
    func body(content: Content) -> some View {
        if offline {
            content.navigationSubtitle(String(localized: "Offline · sends when you're back online"))
        } else {
            content
        }
    }
}
