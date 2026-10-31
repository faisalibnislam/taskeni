import SwiftUI
import TaskeniKit

/// Quick add: one line in plain language ("Write brief tomorrow 3pm !high #design @priya"),
/// live chips showing what was understood, a board, and an offline queue.
struct QuickAddView: View {
    @Environment(Router.self) private var router
    @Bindable var state: AppState
    @Environment(\.tkDismiss) private var tkDismiss
    @State private var text = ""
    @State private var boardID: String?
    @State private var isSending = false
    @State private var keepOpen = false
    @State private var error: String?
    @State private var boardLabels: [LabelTag] = []
    /// Cancel with something typed asks first; leaving any other way keeps the draft for next time.
    @State private var confirmDiscard = false
    @State private var discarded = false
    @FocusState private var focused: Bool

    private var parsed: QuickAddResult {
        QuickAdd.parse(text, context: QuickAddContext(
            today: state.today,
            members: state.people.isEmpty ? nil : state.people.map { QuickAddMember(id: $0.id, name: $0.name, email: $0.email) },
            labels: boardLabels.isEmpty ? nil : boardLabels.map { QuickAddLabel(id: $0.id, name: $0.name) }))
    }
    private var canAdd: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (boardID ?? state.defaultBoardID) != nil && !isSending && state.isLinked }
    private var boardName: String { state.boards.first { $0.id == boardID }?.name ?? state.prefs.defaultBoardName ?? "Board" }

    private func dismiss() { tkDismiss() }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 8) {
                    Text("New Task")
                        .font(TK.Font.title3)
                        .foregroundStyle(TK.ink)
                        .accessibilityAddTraits(.isHeader)
                    if !state.isOnline {
                        TKTag(text: "Offline", fill: TK.muted, ink: TK.ink2, icon: "cloud-off")
                    }
                    Spacer()
                }

                VStack(alignment: .leading, spacing: 8) {
                    TextField("", text: $text, prompt: Text("Review launch email tomorrow 3pm").foregroundStyle(TK.placeholder), axis: .vertical)
                        .font(TK.Font.body)
                        .foregroundStyle(TK.ink)
                        .lineLimit(2...5)
                        .focused($focused)
                        .submitLabel(.send)
                        .onSubmit(add)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 11)
                        .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                        .overlay(RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).strokeBorder(focused ? TK.focus : TK.border))
                        .background(RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).stroke(TK.focusRing, lineWidth: focused ? 6 : 0).padding(-1))
                        .tkAnimation(TK.Motion.fast, value: focused)
                        .accessibilityLabel("New task")
                        .accessibilityIdentifier("quickAdd.field")
                    if !parsed.tokens.isEmpty {
                        FlowLayout {
                            ForEach(Array(parsed.tokens.enumerated()), id: \.offset) { _, token in
                                HStack(spacing: 5) {
                                    TKIcon(icon(token.kind), size: 12)
                                    Text(token.display)
                                }
                                .font(TK.Font.of(12, .medium, .caption))
                                .padding(.horizontal, 8)
                                .frame(height: 22)
                                .background(TK.accentSubtle, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                                .foregroundStyle(TK.ink)
                                .accessibilityElement(children: .ignore)
                                .accessibilityLabel(spoken(token))
                            }
                        }
                        .transition(.opacity)
                    } else {
                        Text("Add details as you type: tomorrow 3pm · !high · #label · @name · every Monday")
                            .font(TK.Font.footnote)
                            .foregroundStyle(TK.ink3)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
                .tkAnimation(TK.Motion.normal, value: parsed.tokens.count)

                Menu {
                    Picker("Board", selection: Binding(get: { boardID ?? state.defaultBoardID ?? "" }, set: { boardID = $0 })) {
                        ForEach(state.boards) { b in Text(b.name).tag(b.id) }
                    }
                } label: {
                    HStack(spacing: 10) {
                        if let b = state.boards.first(where: { $0.id == (boardID ?? state.defaultBoardID) }) {
                            BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 22)
                        }
                        Text(state.boards.isEmpty ? (state.prefs.defaultBoardName ?? "Loading boards…") : boardName).lineLimit(1)
                        Spacer()
                        Image(systemName: "chevron.up.chevron.down").font(.system(size: 12, weight: .semibold)).foregroundStyle(TK.ink3)
                    }
                    .font(TK.Font.body)
                    .foregroundStyle(TK.ink)
                    .padding(.horizontal, 12)
                    .frame(minHeight: 48)
                    .background(TK.subtle, in: RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .contentShape(Rectangle())
                }
                .disabled(state.boards.isEmpty)
                .accessibilityLabel("Board: \(boardName)")
                .accessibilityIdentifier("quickAdd.board")

                if let error {
                    HStack(spacing: 8) {
                        TKIcon("circle-alert", size: 15)
                        Text(error).font(TK.Font.bodySm)
                    }
                    .foregroundStyle(TK.danger)
                }

                Toggle(isOn: $keepOpen) { Text("Add another after this one").font(TK.Font.body).foregroundStyle(TK.ink) }
                    .tint(TK.success)
                    .padding(.vertical, 2)

                HStack(spacing: 10) {
                    TKButton("Cancel", variant: .secondary, fullWidth: true) {
                        if text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty { discarded = true; dismiss() } else { confirmDiscard = true }
                    }
                    .keyboardShortcut(.cancelAction)
                    TKButton(isSending ? "Creating…" : "Create Task", variant: .primary, loading: isSending, fullWidth: true, action: add)
                        .disabled(!canAdd)
                        .keyboardShortcut(.return, modifiers: .command)
                        .accessibilityIdentifier("quickAdd.create")
                }

                if !state.pending.isEmpty { pendingList }
            }
            .padding(.horizontal, 20)
            .padding(.top, 18)
            .padding(.bottom, 16)
            .frame(maxWidth: 560)
            .frame(maxWidth: .infinity)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize)
        .scrollDismissesKeyboard(.interactively)
        .frame(maxHeight: 620)
        .fixedSize(horizontal: false, vertical: true)
        .onAppear {
            boardID = router.quickAddBoardID ?? boardID ?? state.defaultBoardID
            router.quickAddBoardID = nil
            if let draft = router.quickAddDraft { text = draft; router.quickAddDraft = nil }
        }
        // Focus once the sheet is on screen (the field must be in a window to take the keyboard).
        .task {
            await Task.yield()
            focused = true
        }
        // Swiped away or closed with something typed: the draft comes back next time.
        .onDisappear {
            let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if !discarded, !line.isEmpty { router.quickAddDraft = text }
        }
        .confirmationDialog("Discard this task?", isPresented: $confirmDiscard, titleVisibility: .visible) {
            Button("Discard", role: .destructive) { discarded = true; text = ""; dismiss() }
            Button("Keep Editing", role: .cancel) {}
        }
        .task { if state.boards.isEmpty { await state.refreshBoards(); if boardID == nil { boardID = state.defaultBoardID } } }
        .task { await state.loadPeople() }
        .task(id: boardID) {
            guard let id = boardID ?? state.defaultBoardID else { return }
            boardLabels = await state.boardDetail(id)?.labels ?? []
        }
    }

    /// Tasks made offline, waiting to send: retry or remove each.
    private var pendingList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TKSectionTitle(text: "Waiting to send")
                Text("\(state.pending.count)").font(TK.Font.labelSm).monospacedDigit().foregroundStyle(TK.ink3)
            }
            ForEach(state.pending) { item in
                HStack(alignment: .top, spacing: 10) {
                    TKIcon(item.failure == nil ? "clock" : "circle-alert", size: 15)
                        .foregroundStyle(item.failure == nil ? TK.ink3 : TK.danger)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(TK.Font.bodySm).foregroundStyle(TK.ink)
                        Text(item.failure ?? "\(item.boardName ?? "Board") · sends when you're online")
                            .font(TK.Font.meta)
                            .foregroundStyle(item.failure == nil ? TK.ink3 : TK.danger)
                    }
                    Spacer()
                    if item.failure != nil {
                        TKIconButton(icon: "repeat", label: "Try again", variant: .subtle, size: .sm) { Task { await state.retryPending(item.id) } }
                            .frame(minWidth: 32, minHeight: 32)
                    }
                    TKIconButton(icon: "trash", label: "Remove", variant: .destructive, size: .sm) { Task { await state.removePending(item.id) } }
                        .frame(minWidth: 32, minHeight: 32)
                }
                .padding(12)
                .tkRow()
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
        case .priority: return "flag"
        case .label: return "tag"
        case .assignee: return "user"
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
                if keepOpen { focused = true } else { discarded = true; dismiss() }
            } catch {
                Haptics.warning()
                self.error = state.message(for: error)
            }
        }
    }
}
