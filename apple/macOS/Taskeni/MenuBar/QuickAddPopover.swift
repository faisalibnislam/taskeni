import SwiftUI
import TaskeniKit

/// Menu bar popover: natural-language quick add + "Due today" checklist.
struct QuickAddPopover: View {
    let model: AppModel
    let focus: QuickAddFocus
    let close: () -> Void

    @State private var text = ""
    @State private var boardID: String?
    @State private var isCreating = false
    @State private var created: QuickAddService.Outcome?
    @State private var errorText: String?
    @FocusState private var fieldFocused: Bool

    private var parsed: QuickAddResult {
        QuickAdd.parse(text, context: QuickAddContext(today: QuickAdd.today()))
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            header
            Divider()
            if let timer = model.timer {
                timerRow(timer)
                Divider()
            }
            if model.hasToken {
                quickAdd.padding(14)
                Divider()
                dueToday
            } else {
                noToken.padding(18)
                Spacer(minLength: 0)
            }
            Divider()
            footer
        }
        .frame(width: 380)
        .frame(minHeight: 220, maxHeight: 560)
        .background(Theme.backgroundColor)
        .onAppear {
            if boardID == nil { boardID = model.defaultBoardID }
            fieldFocused = true
        }
        .onChange(of: focus.generation) { _, _ in
            fieldFocused = true
            created = nil
            errorText = nil
        }
        .onChange(of: model.defaultBoardID) { _, new in
            if boardID == nil || !model.boards.contains(where: { $0.id == boardID }) { boardID = new }
        }
    }

    // MARK: sections

    private var header: some View {
        HStack(spacing: 8) {
            Image("Mark")
                .resizable()
                .renderingMode(.template)
                .frame(width: 16, height: 16)
            Text("Taskeni").font(.headline)
            if let ws = model.workspaceName {
                Text(ws).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
            }
            Spacer()
            if model.isLoadingBoards || model.isLoadingDue { ProgressView().controlSize(.small) }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
    }

    private func timerRow(_ timer: TimerInfo) -> some View {
        HStack(spacing: 8) {
            Image(systemName: "timer").foregroundStyle(.orange)
            VStack(alignment: .leading, spacing: 1) {
                Text(timer.taskTitle).lineLimit(1)
                HStack(spacing: 4) {
                    Text(timer.taskKey)
                    Text(timerInterval: timer.startedAt...Date.distantFuture, countsDown: false).monospacedDigit()
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Stop") { (NSApp.delegate as? AppDelegate)?.statusItem.stopTimer() }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    private var noToken: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("Link your Taskeni account").font(.headline)
            Text("Sign in to Taskeni in the main window and choose Allow when it asks to link this Mac. The menu bar, Shortcuts and the share extension then work too.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
            Button("Link This Mac…") {
                close()
                (NSApp.delegate as? AppDelegate)?.mainWindow.requestLink(nil)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.yellowColor)
            .foregroundStyle(Theme.inkColor)
        }
    }

    private var quickAdd: some View {
        VStack(alignment: .leading, spacing: 10) {
            TextField("Write brief tomorrow !high #design @priya", text: $text)
                .textFieldStyle(.roundedBorder)
                .controlSize(.large)
                .focused($fieldFocused)
                .disabled(isCreating)
                .onSubmit(create)
                .accessibilityLabel("New task")

            if !parsed.tokens.isEmpty {
                chips
            }

            HStack(spacing: 8) {
                Picker("Board", selection: $boardID) {
                    if model.boards.isEmpty { Text(model.prefs.defaultBoardName ?? "No boards").tag(String?.none) }
                    ForEach(model.boards) { board in
                        Text(board.name).tag(Optional(board.id))
                    }
                }
                .labelsHidden()
                .pickerStyle(.menu)
                .frame(maxWidth: 200)
                Spacer()
                Button(action: create) {
                    if isCreating { ProgressView().controlSize(.small) } else { Text("Add Task") }
                }
                .keyboardShortcut(.defaultAction)
                .disabled(text.trimmingCharacters(in: .whitespaces).isEmpty || boardID == nil || isCreating)
            }

            if let created {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                    Text("Created").foregroundStyle(.secondary)
                    Button(created.task.key) {
                        close()
                        (NSApp.delegate as? AppDelegate)?.open(model.webURL(for: created.task))
                    }
                    .buttonStyle(.link)
                    .help("Open \(created.task.key) in Taskeni")
                    Text(created.task.title).lineLimit(1).truncationMode(.tail)
                }
                .font(.callout)
                if let note = created.note {
                    Text(note).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
                }
            }
            if let errorText {
                Label(errorText, systemImage: "exclamationmark.triangle.fill")
                    .font(.callout)
                    .foregroundStyle(.red)
                    .fixedSize(horizontal: false, vertical: true)
            }
            if let error = model.boardsError, model.boards.isEmpty {
                Text(error).font(.caption).foregroundStyle(.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private var chips: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                ForEach(Array(parsed.tokens.enumerated()), id: \.offset) { _, token in
                    Label(token.display, systemImage: icon(for: token.kind))
                        .font(.caption)
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Capsule().fill(Theme.yellowColor.opacity(0.85)))
                        .foregroundStyle(Theme.inkColor)
                        .help(token.kind == .repeat ? "Repeat rules can't be set from quick add — the first date is used." : token.kind.rawValue.capitalized)
                }
            }
        }
    }

    private func icon(for kind: QuickAddToken.Kind) -> String {
        switch kind {
        case .date: return "calendar"
        case .time: return "clock"
        case .priority: return "flag.fill"
        case .label: return "tag"
        case .assignee: return "person"
        case .repeat: return "repeat"
        }
    }

    private var dueToday: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text("Due today").font(.subheadline.weight(.semibold))
                let open = model.dueToday.filter { !$0.done }.count
                if open > 0 { Text("\(open)").font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
                Spacer()
                Button {
                    Task { await model.refreshDueToday() }
                } label: {
                    Image(systemName: "arrow.clockwise")
                }
                .buttonStyle(.borderless)
                .help("Refresh")
            }
            .padding(.horizontal, 14)
            .padding(.top, 10)

            if let error = model.dueError {
                Text(error).font(.caption).foregroundStyle(.red).padding(.horizontal, 14).fixedSize(horizontal: false, vertical: true)
            }

            if model.dueToday.isEmpty {
                Text(model.dueLoadedAt == nil ? "Loading…" : "Nothing due today.")
                    .font(.callout)
                    .foregroundStyle(.secondary)
                    .padding(.horizontal, 14)
                    .padding(.bottom, 12)
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(model.dueToday) { task in
                            DueRow(task: task, today: QuickAdd.today(), toggle: { done in
                                Task { await model.setDone(task, done) }
                            }, open: {
                                close()
                                (NSApp.delegate as? AppDelegate)?.open(model.webURL(for: task))
                            })
                        }
                    }
                    .padding(.horizontal, 8)
                    .padding(.bottom, 8)
                }
                .frame(maxHeight: 240)
            }
        }
    }

    private var footer: some View {
        HStack {
            Button("Open Taskeni") {
                close()
                (NSApp.delegate as? AppDelegate)?.showMainWindow()
            }
            Spacer()
            Button {
                close()
                (NSApp.delegate as? AppDelegate)?.showSettings()
            } label: {
                Image(systemName: "gearshape")
            }
            .help("Settings")
            Button {
                NSApp.terminate(nil)
            } label: {
                Image(systemName: "power")
            }
            .help("Quit Taskeni")
        }
        .buttonStyle(.borderless)
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
    }

    // MARK: actions

    private func create() {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, let board = boardID ?? model.defaultBoardID, !isCreating else { return }
        isCreating = true
        errorText = nil
        created = nil
        Task {
            defer { isCreating = false }
            do {
                created = try await model.createQuickTask(line, boardID: board)
                text = ""
                fieldFocused = true
                await model.refreshDueToday()
            } catch {
                errorText = error.localizedDescription
            }
        }
    }
}

private struct DueRow: View {
    let task: TaskSummary
    let today: String
    let toggle: @MainActor @Sendable (Bool) -> Void
    let open: () -> Void
    @State private var hovering = false

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Toggle("", isOn: Binding(get: { task.done }, set: toggle))
                .toggleStyle(.checkbox)
                .labelsHidden()
                .help(task.done ? "Reopen" : "Mark done")
            Button(action: open) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(task.title)
                        .strikethrough(task.done)
                        .foregroundStyle(task.done ? .secondary : .primary)
                        .lineLimit(2)
                    HStack(spacing: 6) {
                        Text(task.key)
                        Text(task.board)
                        if let due = task.dueDate, due < today { Text("Overdue").foregroundStyle(.red) }
                        if let time = task.dueTime { Text(time) }
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open in Taskeni")
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(RoundedRectangle(cornerRadius: 6).fill(hovering ? Color.primary.opacity(0.06) : .clear))
        .onHover { hovering = $0 }
    }
}
