import SwiftUI
import TaskeniKit

/// Quick add: one line in plain language ("Write brief tomorrow 3pm !high #design @priya"),
/// live chips showing what was understood, a board, and an offline queue.
struct QuickAddView: View {
    @Environment(Router.self) private var router
    @Bindable var state: AppState
    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var boardID: String?
    @State private var isSending = false
    @State private var keepOpen = false
    @State private var error: String?
    @State private var boardLabels: [LabelTag] = []
    @FocusState private var focused: Bool

    private var parsed: QuickAddResult {
        QuickAdd.parse(text, context: QuickAddContext(
            today: state.today,
            members: state.people.isEmpty ? nil : state.people.map { QuickAddMember(id: $0.id, name: $0.name, email: $0.email) },
            labels: boardLabels.isEmpty ? nil : boardLabels.map { QuickAddLabel(id: $0.id, name: $0.name) }))
    }
    private var canAdd: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (boardID ?? state.defaultBoardID) != nil && !isSending && state.isLinked }
    private var boardName: String { state.boards.first { $0.id == boardID }?.name ?? state.prefs.defaultBoardName ?? "Board" }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        TextField("What needs doing?", text: $text, axis: .vertical)
                            .font(.geist(.title3))
                            .lineLimit(1...5)
                            .focused($focused)
                            .submitLabel(.send)
                            .onSubmit(add)
                            .accessibilityLabel("New task")
                        if !parsed.tokens.isEmpty {
                            FlowLayout {
                                    ForEach(Array(parsed.tokens.enumerated()), id: \.offset) { _, token in
                                        Label(token.display, systemImage: icon(token.kind))
                                            .font(.geist(.caption).weight(.semibold))
                                            .padding(.horizontal, 9)
                                            .frame(height: 26)
                                            .background(Theme.yellowSoft, in: Capsule())
                                            .foregroundStyle(Theme.ink)
                                            .accessibilityLabel(spoken(token))
                                    }
                            }
                            .transition(.opacity.combined(with: .move(edge: .top)))
                        } else {
                            Text("Try “tomorrow 3pm”, “fri”, “!high”, “#design”, “@priya”.")
                                .font(.geist(.footnote))
                                .foregroundStyle(Theme.ink3)
                        }
                    }
                    .padding(16)
                    .card()
                    .animation(.snappy, value: parsed.tokens.count)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Board").font(.geist(.footnote).weight(.semibold)).foregroundStyle(Theme.ink2).textCase(.uppercase).tracking(0.6)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(state.boards) { b in
                                    let on = b.id == (boardID ?? state.defaultBoardID)
                                    Button {
                                        Haptics.select()
                                        boardID = b.id
                                    } label: {
                                        HStack(spacing: 6) {
                                            BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 20)
                                            Text(b.name)
                                            if b.private { Image(systemName: "lock.fill").font(.geist(.caption2)) }
                                        }
                                        .font(.geist(.subheadline).weight(.medium))
                                        .padding(.horizontal, 14)
                                        .frame(height: 36)
                                        .background(on ? Theme.action : Theme.card, in: Capsule())
                                        .overlay(Capsule().strokeBorder(on ? .clear : Theme.line))
                                        .foregroundStyle(on ? Theme.onAction : Theme.ink)
                                    }
                                    .buttonStyle(.plain)
                                    .accessibilityAddTraits(on ? .isSelected : [])
                                }
                                if state.boards.isEmpty { Text(state.prefs.defaultBoardName ?? "Loading boards…").foregroundStyle(Theme.ink3) }
                            }
                        }
                    }

                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle.fill").font(.geist(.subheadline)).foregroundStyle(Theme.danger)
                    }

                    Button(action: add) {
                        HStack {
                            if isSending { ProgressView().tint(Theme.onAction) }
                            Text(isSending ? "Adding…" : "Add to \(boardName)")
                        }
                    }
                    .buttonStyle(PrimaryButtonStyle(fullWidth: true))
                    .disabled(!canAdd)
                    .opacity(canAdd ? 1 : 0.5)
                    .keyboardShortcut(.return, modifiers: .command)

                    Toggle("Add another after this one", isOn: $keepOpen)
                        .font(.geist(.subheadline))
                        .tint(Theme.success)

                    if !state.pending.isEmpty { pendingList }
                }
                .padding(16)
                .frame(maxWidth: 640)
                .frame(maxWidth: .infinity)
            }
            .scrollDismissesKeyboard(.interactively)
            .background(Theme.background)
            .navigationTitle("New task")
            .inlineTitle()
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                if !state.isOnline {
                    ToolbarItem(placement: .principal) {
                        Label("Offline", systemImage: "wifi.slash").font(.geist(.caption).weight(.semibold)).foregroundStyle(Theme.ink2)
                    }
                }
            }
            .onAppear {
                boardID = router.quickAddBoardID ?? boardID ?? state.defaultBoardID
                router.quickAddBoardID = nil
                if let draft = router.quickAddDraft { text = draft; router.quickAddDraft = nil }
                focused = true
            }
            .task { if state.boards.isEmpty { await state.refreshBoards(); if boardID == nil { boardID = state.defaultBoardID } } }
            .task { await state.loadPeople() }
            .task(id: boardID) {
                guard let id = boardID ?? state.defaultBoardID else { return }
                boardLabels = await state.boardDetail(id)?.labels ?? []
            }
        }
    }

    private var pendingList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("Waiting to send").font(.geist(.footnote).weight(.semibold)).foregroundStyle(Theme.ink2).textCase(.uppercase).tracking(0.6)
                Text("\(state.pending.count)").font(.geist(.footnote)).foregroundStyle(Theme.ink3)
            }
            ForEach(state.pending) { item in
                HStack(alignment: .top, spacing: 10) {
                    Image(systemName: item.failure == nil ? "clock.arrow.circlepath" : "exclamationmark.circle.fill")
                        .foregroundStyle(item.failure == nil ? Theme.ink3 : Theme.danger)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).foregroundStyle(Theme.ink)
                        Text(item.failure ?? "\(item.boardName ?? "Board") · sends when you're online")
                            .font(.geist(.caption))
                            .foregroundStyle(item.failure == nil ? Theme.ink3 : Theme.danger)
                    }
                    Spacer()
                    Menu {
                        if item.failure != nil { Button("Try again") { Task { await state.retryPending(item.id) } } }
                        Button("Remove", role: .destructive) { Task { await state.removePending(item.id) } }
                    } label: { Image(systemName: "ellipsis.circle").foregroundStyle(Theme.ink2) }
                    .plainMenu()
                }
                .padding(12)
                .card()
            }
        }
    }

    private func spoken(_ token: QuickAddToken) -> String {
        switch token.kind {
        case .date: return "Due \(token.display)"
        case .time: return "At \(token.display)"
        case .priority: return "Priority \(token.display)"
        case .label: return "Label \(token.display)"
        case .assignee: return "Assign to \(token.display)"
        case .repeat: return "Repeats \(token.display)"
        }
    }

    private func icon(_ kind: QuickAddToken.Kind) -> String {
        switch kind {
        case .date: return "calendar"
        case .time: return "clock"
        case .priority: return "flag.fill"
        case .label: return "tag.fill"
        case .assignee: return "person.fill"
        case .repeat: return "repeat"
        }
    }

    private func add() {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, let board = boardID ?? state.defaultBoardID, !isSending else { return }
        isSending = true
        error = nil
        Task {
            defer { isSending = false }
            do {
                switch try await state.add(line, boardID: board) {
                case .created(let outcome):
                    Haptics.success()
                    state.toast = ToastMessage(text: "Added \(outcome.task.key)" + (outcome.note.map { ". \($0)" } ?? ""), icon: "plus.circle.fill", undoTitle: "Open", undo: { [router] in router.openTask(outcome.task.key) })
                    Platform.announce("Added \(outcome.task.key)")
                case .queued:
                    Haptics.tap()
                    state.toast = ToastMessage(text: "Saved offline. It'll be sent when you're back online.", icon: "tray.and.arrow.down.fill")
                }
                text = ""
                if keepOpen { focused = true } else { dismiss() }
            } catch {
                Haptics.warning()
                self.error = state.message(for: error)
            }
        }
    }
}
