import SwiftUI
import TaskeniKit

/// New Task (⌘N, the toolbar's +): a field the quick-add parser reads as you type (dates, times,
/// !priority, #labels, @people and repeats become chips; click a chip to keep its words as plain
/// text), the board and list it goes on, and Add. Return adds, ⌘Return adds and keeps the sheet
/// open for the next one, Esc cancels. Pasting several lines offers one task per line or (with
/// Keni AI on) the action items in them, for review before anything is created. Works offline
/// for plain lines (they wait in the queue).
struct QuickAddView: View {
    @State private var text = ""
    @State private var boardID: String?
    @State private var listID: String?
    @State private var keepOpen = false
    @State private var isSending = false
    @State private var error: String?
    @State private var detail: BoardDetail?
    @State private var ignored: Set<String> = []
    @State private var retryKey: (line: String, board: String, key: UUID)?
    @State private var drafts: [QuickAddModel.Draft]?
    @State private var keniOn = false
    @State private var reading = false
    @State private var removing: PendingTask?
    @State private var recovering: PendingTask?
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss
    @Environment(Router.self) private var router

    private var state: AppState { AppState.shared }

    private var context: QuickAddContext {
        let people = detail?.people.isEmpty == false ? detail!.people : state.people
        return QuickAddContext(
            today: state.today,
            members: people.isEmpty ? nil : people.map { QuickAddMember(id: $0.id, name: $0.name, email: $0.email) },
            labels: (detail?.labels ?? []).isEmpty ? nil : detail!.labels.map { QuickAddLabel(id: $0.id, name: $0.name) })
    }

    private var lines: [String] { QuickAddModel.lines(text) }
    private var multi: Bool { lines.count > 1 }
    private var resolvedBoard: String? { boardID ?? state.defaultBoardID }
    private var board: Board? { state.boards.first { $0.id == resolvedBoard } }
    private var lists: [(id: String, name: String)] {
        if let d = detail, d.id == resolvedBoard, !d.lists.isEmpty { return d.lists.map { ($0.id, $0.name) } }
        return (board?.lists ?? []).map { ($0.id, $0.name) }
    }
    private var canAdd: Bool {
        !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && resolvedBoard != nil && !isSending && state.isLinked
    }

    var body: some View {
        VStack(spacing: 0) {
            if let drafts {
                QuickAddReview(drafts: Binding(get: { drafts }, set: { self.drafts = $0 }), detail: detail, boardName: board?.name ?? "")
            } else {
                form
            }
            footer
        }
        .frame(width: 560)
        .frame(minHeight: drafts == nil ? 300 : 440)
        .modifier(HomePendingAlerts(removing: $removing, recovering: $recovering))
        .onAppear {
            if text.isEmpty, let draft = router.quickAddDraft { text = draft }
            if boardID == nil { boardID = router.quickAddBoardID ?? state.defaultBoardID }
            listID = router.quickAddListID
        }
        .onChange(of: text) { _, new in
            router.quickAddDraft = new.isEmpty ? nil : new
            if error != nil { error = nil }
            ignored = []
        }
        .task {
            if state.boards.isEmpty { await state.refreshBoards() }
            if state.people.isEmpty { await state.loadPeople() }
            keniOn = await QuickAddSender.keniOn()
        }
        .task {
            try? await Task.sleep(for: .milliseconds(150))
            focused = true
        }
        .task(id: resolvedBoard) {
            guard let id = resolvedBoard else { return }
            detail = await state.boardDetail(id)
        }
        .homeCardID("quickAdd")
    }

    // MARK: - The form

    private var form: some View {
        let parsed = QuickAdd.parse(text, context: context)
        let applied = QuickAddModel.apply(text, parsed, ignored: ignored)
        return VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Text("New Task").font(.dialogTitle).accessibilityAddTraits(.isHeader)
                if !state.isOnline {
                    HomeTag(text: String(localized: "Offline"), ink: Palette.warning, fill: Palette.warningFill)
                        .help("It will be sent when you're back online.")
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                TextField("Task", text: $text, prompt: Text("Review launch email tomorrow 3pm @lena #email !high"), axis: .vertical)
                    .textFieldStyle(.plain)
                    .font(.geist(.title3))
                    .lineLimit(multi ? 4...10 : 1...5)
                    .focused($focused)
                    .onSubmit { primary(keepOpen: keepOpen) }
                    .padding(10)
                    .background(Palette.background, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(focused ? Palette.accent.opacity(0.5) : Palette.separator, lineWidth: focused ? 1.5 : 0.5))
                    .accessibilityLabel("New task")
                    .accessibilityIdentifier("quickAdd.field")

                if multi {
                    Label(String(localized: "\(lines.count) lines. Create them as separate tasks, or let Keni AI find the action items."), lucide: "list")
                        .font(.subheadline).foregroundStyle(Palette.secondary)
                } else if parsed.tokens.isEmpty {
                    Text("Add details as you type: @person  #label  !priority  “tomorrow 3pm”  “every monday”. ⌘↩ adds and keeps this open.")
                        .font(.subheadline).foregroundStyle(Palette.secondary)
                        .fixedSize(horizontal: false, vertical: true)
                } else {
                    QuickAddFlow(spacing: 6) {
                        ForEach(parsed.tokens, id: \.start) { token in
                            let key = QuickAddModel.key(token)
                            QuickAddChip(token: token, words: (text as NSString).substring(with: NSRange(location: token.start, length: token.end - token.start)),
                                         off: ignored.contains(key)) {
                                Motion.perform(Motion.snappy) {
                                    if ignored.contains(key) { ignored.remove(key) } else { ignored.insert(key) }
                                }
                            }
                        }
                    }
                    .accessibilityElement(children: .contain)
                    .accessibilityLabel("Understood")
                    HStack(spacing: 4) {
                        Text("Title:").foregroundStyle(Palette.secondary)
                        Text(applied.title).foregroundStyle(Palette.ink).lineLimit(1)
                        if applied.repeat != nil {
                            Text("· set the repeat on the task after adding it").foregroundStyle(Palette.secondary)
                        }
                    }
                    .font(.subheadline)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(Text("Title: \(applied.title)"))
                    .accessibilityIdentifier("quickAdd.title")
                }
            }
            .motion(Motion.snappy, value: parsed.tokens.map(\.start))

            Grid(alignment: .leading, horizontalSpacing: 10, verticalSpacing: 10) {
                GridRow {
                    Text("Board").foregroundStyle(Palette.secondary).gridColumnAlignment(.trailing)
                    HStack(spacing: 8) {
                        if let b = board {
                            BoardTile(id: b.id, icon: b.icon, color: b.colorHex, size: 20)
                        }
                        Picker("Board", selection: Binding(get: { resolvedBoard ?? "" }, set: { id in
                            boardID = id
                            listID = nil
                            ignored = []
                            router.quickAddBoardID = id
                        })) {
                            if resolvedBoard == nil { Text("Choose a Board").tag("") }
                            ForEach(state.boards) { b in Text(b.name).tag(b.id) }
                        }
                        .labelsHidden()
                        .fixedSize()
                        .accessibilityIdentifier("quickAdd.board")
                    }
                }
                if lists.count > 1 {
                    GridRow {
                        Text("List").foregroundStyle(Palette.secondary)
                        Picker("List", selection: Binding(get: { listID ?? "" }, set: { listID = $0.isEmpty ? nil : $0 })) {
                            Text("First List").tag("")
                            Divider()
                            ForEach(lists, id: \.id) { l in Text(l.name).tag(l.id) }
                        }
                        .labelsHidden()
                        .fixedSize()
                        .padding(.leading, board == nil ? 0 : 28)
                        .accessibilityIdentifier("quickAdd.list")
                    }
                }
            }

            Toggle("Add another after this one", isOn: $keepOpen)
                .toggleStyle(.checkbox)
                .accessibilityIdentifier("quickAdd.keepOpen")

            if let error {
                Label { Text(error).foregroundStyle(Palette.danger) } icon: {
                    Icon("circle-alert", size: 14).foregroundStyle(Palette.danger)
                }
                .font(.callout)
                .accessibilityIdentifier("quickAdd.error")
            }

            if !state.pending.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text(state.pending.count == 1 ? String(localized: "Waiting to send 1 task") : String(localized: "Waiting to send \(state.pending.count) tasks"))
                        .font(.subheadline)
                    ForEach(state.pending) { item in
                        HomePendingRow(item: item, retry: { Task { await state.retryPending(item.id) } },
                                       recover: { recovering = item }, remove: { removing = item })
                    }
                }
            }
        }
        .padding(20)
    }

    // MARK: - Footer

    /// Mac order: alternates on the left; Cancel (or Back) then the default button on the right.
    private var footer: some View {
        HStack(spacing: 8) {
            if let drafts {
                Spacer()
                if isSending { ProgressView().controlSize(.small) }
                let n = drafts.filter { $0.on && !$0.title.trimmingCharacters(in: .whitespaces).isEmpty }.count
                Button("Back") { Motion.perform { self.drafts = nil } }
                    .keyboardShortcut(.cancelAction)
                Button(n == 1 ? String(localized: "Create 1 Task") : String(localized: "Create \(n) Tasks")) { createDrafts() }
                    .buttonStyle(.prominent)
                    .keyboardShortcut(.defaultAction)
                    .disabled(n == 0 || isSending || resolvedBoard == nil)
                    .accessibilityIdentifier("quickAdd.createDrafts")
            } else {
                if multi {
                    if keniOn {
                        Button {
                            findActionItems()
                        } label: {
                            Label { Text(reading ? "Keni AI Is Reading…" : "Find Action Items") } icon: { KeniMark(size: 14) }
                        }
                        .disabled(reading || resolvedBoard == nil)
                        .accessibilityIdentifier("quickAdd.findItems")
                    }
                } else {
                    // ⌘Return: add, and stay open for the next task.
                    Button("Add and Keep Open") { add(keepOpen: true) }
                        // Only while the task field has focus: ⌘↩ elsewhere is Task › Mark as Done.
                        .keyboardShortcut(focused ? KeyboardShortcut(.return, modifiers: .command) : nil)
                        .disabled(!canAdd)
                        .help("Add this task and start another (⌘↩)")
                }
                Spacer()
                if isSending || reading { ProgressView().controlSize(.small) }
                Button("Cancel", role: .cancel) { dismiss() }
                    .keyboardShortcut(.cancelAction)
                    .accessibilityIdentifier("quickAdd.cancel")
                if multi {
                    Button(String(localized: "One Task per Line (\(lines.count))")) { splitLines() }
                        .buttonStyle(.prominent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(resolvedBoard == nil)
                        .accessibilityIdentifier("quickAdd.split")
                } else {
                    Button("Add Task") { add(keepOpen: keepOpen) }
                        .buttonStyle(.prominent)
                        .keyboardShortcut(.defaultAction)
                        .disabled(!canAdd)
                        .help("Add (↩)")
                        .accessibilityIdentifier("quickAdd.create")
                }
            }
        }
        .padding(.horizontal, DialogMetrics.margin)
        .padding(.top, 12)
        .padding(.bottom, DialogMetrics.margin)
    }

    // MARK: - Work

    private func primary(keepOpen: Bool) {
        if multi { splitLines() } else { add(keepOpen: keepOpen) }
    }

    private func splitLines() {
        Motion.perform { drafts = QuickAddModel.drafts(text, context: context) }
    }

    private func findActionItems() {
        guard let board = resolvedBoard, !reading else { return }
        reading = true
        error = nil
        Task {
            defer { reading = false }
            do {
                let found = try await QuickAddSender.actionItems(text, boardID: board)
                if found.isEmpty {
                    state.toast = ToastMessage(text: String(localized: "No action items found"), icon: "info")
                } else {
                    Motion.perform { drafts = found }
                }
            } catch {
                self.error = String(localized: "Couldn't read the notes. \(state.message(for: error))")
            }
        }
    }

    private func add(keepOpen: Bool) {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canAdd, let board = resolvedBoard else { return }
        if multi { splitLines(); return }
        // One key per line and board, so a retry after a timeout never adds the task twice.
        let key = retryKey.flatMap { $0.line == line && $0.board == board ? $0.key : nil } ?? UUID()
        retryKey = (line, board, key)
        let parsed = QuickAdd.parse(line, context: context)
        let custom = !ignored.isEmpty || listID != nil
        let applied = QuickAddModel.apply(line, parsed, ignored: ignored)
        isSending = true
        error = nil
        Task {
            defer { isSending = false }
            do {
                let sent: QuickAddSender.Sent
                if custom {
                    let task = try await QuickAddSender.create(QuickAddModel.task(applied, board: board, list: listID, clientKey: key.uuidString))
                    sent = .created(task, note: applied.repeat != nil ? String(localized: "Set the repeat on the task.") : nil)
                    Task { await state.refreshHome() }
                } else {
                    sent = try await QuickAddSender.add(line, boardID: board, key: key)
                }
                retryKey = nil
                switch sent {
                case .created(let task, let note):
                    Haptics.success()
                    let added = String(localized: "Added \(task.key)")
                    state.toast = ToastMessage(text: added + (note.map { ". \($0)" } ?? ""), icon: "plus",
                                               undoTitle: String(localized: "Open"), undo: { [router] in router.openTask(task.key) })
                    Platform.announce(added)
                case .queued:
                    state.toast = ToastMessage(text: String(localized: "Saved offline. It'll be sent when you're back online."), icon: "cloud-off")
                }
                text = ""
                router.quickAddDraft = nil
                if keepOpen { focused = true } else { dismiss() }
            } catch {
                Haptics.warning()
                self.error = state.message(for: error)
            }
        }
    }

    private func createDrafts() {
        guard let board = resolvedBoard, let all = drafts else { return }
        let chosen = all.filter { $0.on && !$0.title.trimmingCharacters(in: .whitespaces).isEmpty }
        guard !chosen.isEmpty else { return }
        isSending = true
        error = nil
        let list = listID
        Task {
            defer { isSending = false }
            var made = 0
            var failed: [QuickAddModel.Draft] = []
            var lastError: Error?
            for d in chosen {
                do {
                    _ = try await QuickAddSender.create(d.task(board: board, list: list))
                    made += 1
                } catch {
                    failed.append(d)
                    lastError = error
                }
            }
            if made > 0 {
                Haptics.success()
                state.toast = ToastMessage(text: made == 1 ? String(localized: "1 task created") : String(localized: "\(made) tasks created"), icon: "plus")
                Task { await state.refreshHome() }
            }
            if let lastError {
                // Keep what didn't go, to try again.
                drafts = failed
                error = state.message(for: lastError)
                state.toast = ToastMessage(text: String(localized: "\(failed.count) not created. \(state.message(for: lastError))"), isError: true)
            } else {
                text = ""
                router.quickAddDraft = nil
                drafts = nil
                dismiss()
            }
        }
    }
}

// MARK: - Chips

/// A recognised token. Click it to keep its words as plain text (struck through), again to use it.
private struct QuickAddChip: View {
    let token: QuickAddToken
    let words: String
    let off: Bool
    let toggle: () -> Void
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let tint: (ink: Color, fill: Color) = switch token.kind {
        case .priority: (Palette.priority(token.value).ink, Palette.raised)
        case .label: (Tone.hashed(token.display).ink, Tone.hashed(token.display).fill)
        case .date, .time, .repeat: (Palette.info, Palette.infoFill)
        default: (Palette.ink, Palette.raised)
        }
        Button(action: toggle) {
            HStack(spacing: 4) {
                Icon(QuickAddChips.icon(token.kind), size: 12, relativeTo: .subheadline)
                Text(token.display).lineLimit(1).strikethrough(off)
                if !off {
                    Image(lucide: "x", size: 10).opacity(0.6).accessibilityHidden(true)
                }
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(off ? Palette.tertiary : tint.ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(off ? Color.clear : tint.fill, in: Capsule())
            .overlay(Capsule().strokeBorder(off ? Palette.separator : .clear, lineWidth: 1))
            .contentShape(Capsule())
        }
        .buttonStyle(.plain)
        .help(off ? String(localized: "Use as \(QuickAddChips.kindName(token.kind))") : String(localized: "Keep “\(words)” as text"))
        .accessibilityLabel(QuickAddChips.spoken(token))
        .accessibilityValue(off ? Text("Kept as text") : Text("Applied"))
        .accessibilityHint(off ? Text("Applies it to the task") : Text("Keeps the words in the title instead"))
        .accessibilityIdentifier("quickAdd.chip.\(token.kind.rawValue)")
        .transition(reduce ? .opacity : .scale(scale: 0.8).combined(with: .opacity))
    }
}

/// The parser's token kinds: icons and spoken names.
enum QuickAddChips {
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

    static func kindName(_ kind: QuickAddToken.Kind) -> String {
        switch kind {
        case .date: String(localized: "the due date")
        case .time: String(localized: "the time")
        case .priority: String(localized: "the priority")
        case .label: String(localized: "a label")
        case .assignee: String(localized: "an assignee")
        case .repeat: String(localized: "the repeat")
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

// MARK: - Review

/// The tasks a paste would make (one per line, or Keni AI's action items): nothing is created
/// until confirmed; untick what you don't want and edit titles in place.
private struct QuickAddReview: View {
    @Binding var drafts: [QuickAddModel.Draft]
    let detail: BoardDetail?
    let boardName: String

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 2) {
                Text(drafts.count == 1 ? String(localized: "Review 1 Task") : String(localized: "Review \(drafts.count) Tasks"))
                    .font(.dialogTitle).accessibilityAddTraits(.isHeader)
                Text(String(localized: "On \(boardName). Nothing is created until you confirm. Untick anything you don't want."))
                    .font(.subheadline).foregroundStyle(Palette.secondary)
            }
            .padding([.horizontal, .top], 20)
            List {
                ForEach($drafts) { $d in
                    HStack(alignment: .top, spacing: 10) {
                        Toggle("Create", isOn: $d.on)
                            .toggleStyle(.checkbox)
                            .labelsHidden()
                            .accessibilityLabel(Text("Create “\(d.title)”"))
                        VStack(alignment: .leading, spacing: 4) {
                            TextField("Title", text: $d.title)
                                .textFieldStyle(.plain)
                                .font(.taskName)
                                .foregroundStyle(d.on ? Palette.ink : Palette.tertiary)
                            let tags = tags(d)
                            if !tags.isEmpty {
                                HStack(spacing: 6) {
                                    ForEach(tags, id: \.self) { LabelChip(name: $0, tone: nil) }
                                }
                            }
                        }
                    }
                    .padding(.vertical, 3)
                    .accessibilityElement(children: .contain)
                }
            }
            .listStyle(.inset)
            .homeCardID("quickAdd.review")
        }
    }

    private func tags(_ d: QuickAddModel.Draft) -> [String] {
        var out: [String] = []
        let people = d.assigneeIds.compactMap { id in (detail?.people.first { $0.id == id }?.name ?? AppState.shared.people.first { $0.id == id }?.name)?.split(separator: " ").first.map(String.init) }
        if !people.isEmpty { out.append(people.joined(separator: ", ")) }
        if let due = d.dueDate { out.append(DueText.label(due, today: AppState.shared.today)) }
        if d.priority != "none" { out.append(Palette.priority(d.priority).label) }
        out += d.labelIds.compactMap { id in detail?.labels.first { $0.id == id }?.name }
        return out
    }
}
