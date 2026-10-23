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
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    Text("New task")
                        .font(.geist(size: 22, weight: .light, relativeTo: .title2))
                        .tracking(-0.5)
                        .foregroundStyle(Theme.ink)
                        .accessibilityAddTraits(.isHeader)
                    if !state.isOnline {
                        Label("Offline", systemImage: "wifi.slash").font(.geist(.caption).weight(.semibold)).foregroundStyle(Theme.ink2)
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark").font(.system(size: 13, weight: .medium)).foregroundStyle(Theme.ink2).frame(width: 30, height: 30)
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Close")
                }

                VStack(alignment: .leading, spacing: 6) {
                    Text("Task").font(.geist(size: 13, weight: .medium, relativeTo: .footnote)).foregroundStyle(Theme.ink2)
                    TextField("Review launch email tomorrow 3pm @lena #email !high", text: $text, axis: .vertical)
                        .font(.geist(size: 15, relativeTo: .body))
                        .lineLimit(2...5)
                        .focused($focused)
                        .submitLabel(.send)
                        .onSubmit(add)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 10)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 6, style: .continuous).strokeBorder(focused ? Theme.ink.opacity(0.45) : Web.border))
                        .accessibilityLabel("New task")
                    if !parsed.tokens.isEmpty {
                        FlowLayout {
                            ForEach(Array(parsed.tokens.enumerated()), id: \.offset) { _, token in
                                Label(token.display, systemImage: icon(token.kind))
                                    .font(.geist(size: 12, weight: .medium, relativeTo: .caption))
                                    .padding(.horizontal, 8)
                                    .frame(height: 24)
                                    .background(Theme.yellowSoft, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                                    .foregroundStyle(Theme.ink)
                                    .accessibilityLabel(spoken(token))
                            }
                        }
                        .transition(.opacity)
                    } else {
                        Text("Use @person, #label, !priority, dates like “tomorrow 3pm” or “next fri”, and “every monday”.")
                            .font(.geist(size: 12, relativeTo: .caption))
                            .foregroundStyle(Theme.ink3)
                    }
                }
                .animation(.snappy, value: parsed.tokens.count)

                VStack(alignment: .leading, spacing: 6) {
                    Text("Board").font(.geist(size: 13, weight: .medium, relativeTo: .footnote)).foregroundStyle(Theme.ink2)
                    Menu {
                        ForEach(state.boards) { b in
                            Button { Haptics.select(); boardID = b.id } label: {
                                if b.id == (boardID ?? state.defaultBoardID) { Label(b.name, systemImage: "checkmark") } else { Text(b.name) }
                            }
                        }
                    } label: {
                        HStack(spacing: 8) {
                            if let b = state.boards.first(where: { $0.id == (boardID ?? state.defaultBoardID) }) {
                                BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 18)
                            }
                            Text(state.boards.isEmpty ? (state.prefs.defaultBoardName ?? "Loading boards…") : boardName).lineLimit(1)
                            Spacer()
                            Image(systemName: "chevron.down").font(.system(size: 10, weight: .semibold)).foregroundStyle(Theme.ink3)
                        }
                        .font(.geist(size: 14, relativeTo: .subheadline))
                        .foregroundStyle(Theme.ink)
                        .padding(.horizontal, 10)
                        .frame(height: 36)
                        .background(Theme.card, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Web.border))
                    }
                    .menuIndicator(.hidden)
                    .disabled(state.boards.isEmpty)
                    .accessibilityLabel("Board: \(boardName)")
                }

                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill").font(.geist(.subheadline)).foregroundStyle(Theme.danger)
                }

                Toggle("Add another after this one", isOn: $keepOpen)
                    .font(.geist(size: 13, relativeTo: .footnote))
                    .foregroundStyle(Theme.ink2)
                    .tint(Theme.action)

                HStack(spacing: 8) {
                    Spacer()
                    Button("Cancel") { dismiss() }
                        .buttonStyle(WebButtonStyle(kind: .subtle))
                    Button(action: add) {
                        HStack(spacing: 6) {
                            if isSending { ProgressView().controlSize(.small).tint(Theme.onAction) }
                            Text(isSending ? "Creating…" : "Create task")
                        }
                    }
                    .buttonStyle(WebButtonStyle(kind: .ink))
                    .disabled(!canAdd)
                    .opacity(canAdd ? 1 : 0.45)
                    .keyboardShortcut(.return, modifiers: .command)
                }

                if !state.pending.isEmpty { pendingList }
            }
            .padding(20)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.card)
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
                .webPanel(fill: Web.row)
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
