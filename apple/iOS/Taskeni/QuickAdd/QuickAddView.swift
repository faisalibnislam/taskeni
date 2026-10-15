import SwiftUI
import TaskeniKit

/// Native quick add: natural-language line, live chips, board picker, offline queue.
struct QuickAddView: View {
    @Bindable var state: AppState
    let isSheet: Bool

    @Environment(\.dismiss) private var dismiss
    @State private var text = ""
    @State private var boardID: String?
    @State private var isSending = false
    @State private var message: String?
    @State private var isError = false
    @State private var lastCreated: TaskSummary?
    @FocusState private var focused: Bool

    private var parsed: QuickAddResult { QuickAdd.parse(text, context: QuickAddContext(today: QuickAdd.today())) }

    var body: some View {
        Form {
            if !state.isLinked {
                Section {
                    Label("Link your account on the Boards tab first.", systemImage: "link")
                }
            }
            Section {
                TextField("Write brief tomorrow !high #design @priya", text: $text, axis: .vertical)
                    .focused($focused)
                    .submitLabel(.done)
                    .onSubmit(add)
                    .accessibilityLabel("New task")
                if !parsed.tokens.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(parsed.tokens.enumerated()), id: \.offset) { _, token in
                                Label(token.display, systemImage: icon(token.kind))
                                    .font(.caption.weight(.medium))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 4)
                                    .background(Capsule().fill(Theme.yellow))
                                    .foregroundStyle(Theme.inkFixed)
                                    .accessibilityLabel("\(token.kind.rawValue): \(token.display)")
                            }
                        }
                    }
                    .listRowInsets(EdgeInsets(top: 6, leading: 16, bottom: 6, trailing: 16))
                }
                Picker("Board", selection: $boardID) {
                    if state.boards.isEmpty { Text(state.prefs.defaultBoardName ?? "—").tag(state.defaultBoardID) }
                    ForEach(state.boards) { Text($0.name).tag(Optional($0.id)) }
                }
            } footer: {
                Text("Dates (today, fri, next week, oct 20), times (3pm), !priority, #label and @person are understood.")
            }

            Section {
                Button(action: add) {
                    HStack {
                        Spacer()
                        if isSending { ProgressView() } else { Text("Add Task").bold() }
                        Spacer()
                    }
                }
                .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty || boardID == nil || isSending || !state.isLinked)
                .listRowBackground(Theme.yellow)
                .foregroundStyle(Theme.inkFixed)
            }

            if let message {
                Section {
                    HStack {
                        Label(message, systemImage: isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .foregroundStyle(isError ? .red : .primary)
                        Spacer()
                        if let task = lastCreated {
                            Button("Open") { state.openWeb(state.webURL(for: task)) }
                        }
                    }
                }
            }

            if !state.pending.isEmpty {
                Section {
                    ForEach(state.pending) { item in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(item.title)
                            Text(item.failure ?? "Waiting to send · \(item.boardName ?? "board")")
                                .font(.caption)
                                .foregroundStyle(item.failure == nil ? Color.secondary : Color.red)
                        }
                        .swipeActions {
                            Button("Remove", role: .destructive) { Task { await state.removePending(item.id) } }
                            if item.failure != nil {
                                Button("Retry") { Task { await state.retryPending(item.id) } }.tint(.blue)
                            }
                        }
                    }
                } header: {
                    Text("Pending (\(state.pending.count))")
                } footer: {
                    Text(state.isOnline ? "Sending…" : "You're offline. These are sent automatically when you're back online.")
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Quick Add")
        .navigationBarTitleDisplayMode(isSheet ? .inline : .large)
        .toolbar {
            if isSheet {
                ToolbarItem(placement: .cancellationAction) { Button("Close") { dismiss() } }
            }
            if !state.isOnline {
                ToolbarItem(placement: .status) { Label("Offline", systemImage: "wifi.slash").labelStyle(.titleAndIcon) }
            }
        }
        .onAppear {
            if boardID == nil { boardID = state.defaultBoardID }
            #if DEBUG
            if let demo = state.demoQuickAddText { text = demo; return }
            #endif
            focused = true
        }
        .onChange(of: state.defaultBoardID) { _, new in if boardID == nil { boardID = new } }
        .task { if state.boards.isEmpty { await state.refreshBoards() } }
    }

    private func icon(_ kind: QuickAddToken.Kind) -> String {
        switch kind {
        case .date: return "calendar"
        case .time: return "clock"
        case .priority: return "flag.fill"
        case .label: return "tag"
        case .assignee: return "person"
        case .repeat: return "repeat"
        }
    }

    private func add() {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, let board = boardID ?? state.defaultBoardID, !isSending else { return }
        isSending = true
        message = nil
        lastCreated = nil
        Task {
            defer { isSending = false }
            do {
                switch try await state.add(line, boardID: board) {
                case .created(let outcome):
                    lastCreated = outcome.task
                    message = "Created \(outcome.task.key)" + (outcome.note.map { " — \($0)" } ?? "")
                    isError = false
                    UIAccessibility.post(notification: .announcement, argument: "Created \(outcome.task.key)")
                case .queued:
                    message = "Saved offline — it'll be sent when you're back online."
                    isError = false
                }
                text = ""
            } catch {
                message = error.localizedDescription
                isError = true
            }
        }
    }
}
