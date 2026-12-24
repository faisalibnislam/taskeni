import SwiftUI
import TaskeniKit

/// Every dialog of a board, whichever screen opened it (board menu, All boards, list menus, toasts).
enum BoardDialog: Identifiable, Equatable {
    case rename(String), look(String), members(String), labels(String), fields(String), completion(String), totals(String)
    case limit(list: String), idle(list: String)
    case templates(String), archived(String), share(String), automations(String), form(String), email(String), duplicate(String)
    case category(String), newCategory(board: String?)
    case saveFilter(String, BoardFilters)
    case addTask(String, day: String), setDate(task: String), series(task: String, day: String)
    case guide(String)

    var id: String { "\(self)" }
}

extension View {
    func boardDialogs(_ item: Binding<BoardDialog?>) -> some View {
        sheet(item: item) { d in BoardDialogView(dialog: d) { item.wrappedValue = $0 } }
    }
}

private struct BoardDialogView: View {
    let dialog: BoardDialog
    /// Opens another dialog in this one's place, or closes it.
    let show: (BoardDialog?) -> Void
    @Environment(Engine.self) private var engine

    var body: some View {
        switch dialog {
        case .limit(let list): if let l = engine.state.lists[list] { ListLimitDialog(list: l) }
        case .idle(let list): if let l = engine.state.lists[list] { ListIdleDialog(list: l) }
        case .newCategory(let board): NewCategoryDialog(board: board)
        case .setDate(let task): if let t = engine.state.tasks[task] { TaskDateDialog(task: t, show: show) }
        case .series(let task, let day): SeriesMoveDialog(taskId: task, day: day)
        case .rename(let id): with(id) { BoardRenameDialog(board: $0) }
        case .look(let id): with(id) { BoardLookDialog(board: $0) }
        case .members(let id): with(id) { BoardMembersDialog(board: $0) }
        case .labels(let id): with(id) { BoardLabelsDialog(board: $0) }
        case .fields(let id): with(id) { BoardFieldsDialog(board: $0) }
        case .completion(let id): with(id) { BoardCompletionDialog(board: $0) }
        case .totals(let id): with(id) { BoardTotalsDialog(board: $0) }
        case .templates(let id): with(id) { BoardTemplatesDialog(board: $0) }
        case .archived(let id): with(id) { BoardArchivedDialog(board: $0) }
        case .share(let id): with(id) { BoardShareDialog(board: $0) }
        case .automations(let id): with(id) { BoardAutomationsDialog(board: $0) }
        case .form(let id): with(id) { BoardFormDialog(board: $0) }
        case .email(let id): with(id) { BoardEmailDialog(board: $0) }
        case .duplicate(let id): with(id) { BoardDuplicateDialog(board: $0) }
        case .category(let id): with(id) { BoardCategoryDialog(board: $0, show: show) }
        case .saveFilter(let id, let f): with(id) { SaveFilterDialog(board: $0, filters: f) }
        case .addTask(let id, let day): with(id) { CalendarAddDialog(board: $0, day: day) }
        case .guide(let id): with(id) { GuideVisitDialog(board: $0) }
        }
    }

    @ViewBuilder private func with<C: View>(_ id: String, @ViewBuilder _ content: (Doc) -> C) -> some View {
        if let b = engine.state.boards[id] { content(b) } else {
            TKDialog("This board no longer exists") { Text("It may have been deleted.").tkFont(.bodySm).foregroundStyle(TK.textSecondary) }
        }
    }
}

// MARK: parts the dialogs share

/// A label over a control, as `DS.Select label=` and `DS.Input label=` have.
struct BoardField<C: View>: View {
    let label: String
    var hint: String?
    /// The web's selects are 260 wide, not the full dialog.
    var width: CGFloat?
    @ViewBuilder let content: C

    init(_ label: String, hint: String? = nil, width: CGFloat? = nil, @ViewBuilder content: () -> C) {
        self.label = label; self.hint = hint; self.width = width; self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(label).tkFont(.label).foregroundStyle(TK.textSecondary)
            content.accessibilityLabel(Text(label)).frame(maxWidth: width ?? .infinity, alignment: .leading)
            if let hint { Text(hint).tkFont(.meta).foregroundStyle(TK.textTertiary).fixedSize(horizontal: false, vertical: true) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// `DS.Checkbox` with its label (and description); the whole row taps.
struct BoardCheckRow: View {
    let label: String
    var description: String?
    @Binding var isOn: Bool

    var body: some View {
        Button { isOn.toggle() } label: {
            HStack(alignment: description == nil ? .center : .top, spacing: 8) {
                RoundedRectangle(cornerRadius: 2).fill(isOn ? TK.accent : TK.surfaceDefault)
                    .overlay(RoundedRectangle(cornerRadius: 2).strokeBorder(isOn ? TK.accent : TK.borderDefault, lineWidth: 1))
                    .overlay { if isOn { TKIcon("check", size: 9, strokeWidth: 2.25).foregroundStyle(TK.textInverse) } }
                    .frame(width: 15, height: 15).padding(.top, description == nil ? 0 : 2)
                VStack(alignment: .leading, spacing: 2) {
                    Text(label).tkFont(.bodySm).foregroundStyle(TK.textPrimary)
                    if let description { Text(description).tkFont(.meta).foregroundStyle(TK.textTertiary) }
                }
                .multilineTextAlignment(.leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
        }
        .buttonStyle(.plain).tkHitSlop()
        .accessibilityAddTraits(isOn ? .isSelected : [])
    }
}

/// The dialogs' people rows (View.jsx `isPeople`): an eyebrow title with a count, then rows with up to two actions.
struct BoardRowGroup: View {
    struct Row: Identifiable {
        let id: String
        let name: String
        let meta: String
        var avatar: String?
        var color: String? = "gray"
        var badge: (text: String, tone: String)?
        var secondary: (label: String, run: () -> Void)?
        var action: (label: String, variant: TKButton.Variant, run: () -> Void)?
    }

    let title: String
    let rows: [Row]
    var empty: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(title.uppercased()).tkFont(.eyebrow).foregroundStyle(TK.textTertiary).accessibilityLabel(Text(title)).accessibilityAddTraits(.isHeader)
                Text("\(rows.count)").tkFont(.meta).foregroundStyle(TK.textTertiary)
            }
            if rows.isEmpty, let empty { BoardDashedNote(text: empty) }
            VStack(spacing: 0) {
                ForEach(rows) { r in
                    HStack(spacing: 12) {
                        TKAvatar(name: r.name, src: r.avatar, color: r.color, size: .sm)
                        VStack(alignment: .leading, spacing: 0) {
                            Text(r.name).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                            Text(r.meta).tkFont(.meta).foregroundStyle(TK.textTertiary)
                        }
                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        if let b = r.badge { TKTag(text: b.text, tone: b.tone, size: .sm).fixedSize() }
                        if let s = r.secondary { TKButton(s.label, variant: .subtle, size: .sm, action: s.run).fixedSize().accessibilityLabel(Text(s.label + " " + r.name)) }
                        if let a = r.action { TKButton(a.label, variant: a.variant, size: .sm, action: a.run).fixedSize().accessibilityLabel(Text(a.label + " " + r.name)) }
                    }
                    .padding(.vertical, 4).frame(minHeight: 44)
                }
            }
        }
    }
}

struct BoardDashedNote: View {
    let text: String
    var padY: CGFloat = 12

    var body: some View {
        Text(text).tkFont(.bodySm).foregroundStyle(TK.textTertiary).fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 12).padding(.vertical, padY).frame(maxWidth: .infinity, alignment: .leading)
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, style: StrokeStyle(lineWidth: 1, dash: [3, 3])))
    }
}

/// The message to show for a failed server call (features/ui.jsx `errorText`).
func boardErrorText(_ error: Error) -> String {
    // The server's plan messages end with how to upgrade, which an App Store app may not say.
    let m = error.localizedDescription.replacing(/; an owner or admin can upgrade in [^.]*/, with: "")
    return m.isEmpty ? "Something went wrong. Check your connection and try again." : m
}

/// "just now", "5 min ago", "Dec 3" (features/ui.jsx `relDate`).
func boardRelDate(_ at: Double, now: Double = Clock.nowMs) -> String {
    let d = now - at
    if d < 60_000 { return "just now" }
    if d < 3_600_000 { return "\(Int((d / 60_000).rounded())) min ago" }
    if d < 86_400_000 { return "\(Int((d / 3_600_000).rounded())) h ago" }
    let iso = T.toISO(Date(timeIntervalSince1970: at / 1000))
    return iso.prefix(4) == T.todayISO().prefix(4) ? T.fmtShort(iso) : T.fmtLong(iso)
}

// MARK: small dialogs

struct BoardRenameDialog: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""

    var body: some View {
        TKDialog("Rename board") {
            TKInput("Board name", placeholder: "Product development", text: $name, onSubmit: save)
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Save", variant: .primary, fullWidth: true, action: save)
        }
        .onAppear { name = board.string("name") }
    }

    private func save() {
        let v = name.trimmingCharacters(in: .whitespaces)
        if !v.isEmpty { engine.patchBoard(board.id, ["name": .string(v)]) }
        dismiss()
    }
}

/// Icon and colour (`openBoardIcon`): changes apply as they're picked.
struct BoardLookDialog: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let color = TKBoardColor.palette.first { $0.0 == board.str("color") }?.0 ?? TKBoardColor.palette[Int(TKBoardColor.fnv1a(board.id) % UInt32(TKBoardColor.palette.count))].0
        TKDialog("Icon and colour", large: true) {
            BoardLookPicker(icon: Binding(get: { board.str("icon") ?? "columns-3" }, set: { engine.patchBoard(board.id, ["icon": .string($0)]) }),
                            color: Binding(get: { color }, set: { engine.patchBoard(board.id, ["color": .string($0)]) }))
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Done", variant: .primary, fullWidth: true) { dismiss() }
        }
    }
}

struct BoardCompletionDialog: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TKDialog("Completion list", description: "Tasks moved here are marked done.") {
            BoardField("Completion list", width: 260) {
                TKSelect(options: board.strings("listOrder").compactMap { id in engine.state.lists[id].map { (id, $0.string("name")) } },
                         selection: Binding(get: { board.string("completionListId") }, set: { engine.patchBoard(board.id, ["completionListId": .string($0)]) }), placeholder: "Select")
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Done", variant: .primary, fullWidth: true) { dismiss() }
        }
    }
}

struct BoardTotalsDialog: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var source = "none"
    @State private var op = "sum"

    var body: some View {
        let sources = BoardNumbers.sources(board.docs("fields"))
        TKDialog("List totals", description: "Each list header adds up one number for the tasks it shows, and the Table view gets a totals row."
                 + (sources.count > 2 ? "" : " Add a Number field in Custom fields to total it too.")) {
            VStack(spacing: 16) {
                BoardField("Add up", width: 260) { TKSelect(options: [("none", "Nothing (no totals)")] + sources.map { ($0.value, $0.label) }, selection: $source) }
                BoardField("Show", width: 260) { TKSelect(options: [("sum", "Sum"), ("avg", "Average")], selection: $op) }
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Save", variant: .primary, fullWidth: true) {
                engine.patchBoard(board.id, ["listTotals": source == "none" ? .null : ["source": .string(source), "op": .string(op)]])
                dismiss()
                let s = sources.first { $0.value == source }
                toasts.push(Toast(tone: .success, title: s.map { "Lists now show " + (op == "avg" ? "the average " : "the total ") + $0.label.lowercased() } ?? "List totals turned off"))
            }
        }
        .onAppear { source = board.doc("listTotals").string("source", "none"); op = board.doc("listTotals").string("op", "sum") }
    }
}

struct ListLimitDialog: View {
    let list: Doc
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""

    var body: some View {
        TKDialog("Task limit for " + list.string("name"), description: "The count turns red when the list holds more tasks than this. Leave empty for no limit.") {
            TKInput("Maximum tasks", placeholder: "5", text: $draft, onSubmit: save).keyboardType(.numberPad)
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Save limit", variant: .primary, fullWidth: true, action: save)
        }
        .onAppear { draft = list.int("wipLimit").map(String.init) ?? "" }
    }

    private func save() {
        let n = Int(draft.trimmingCharacters(in: .whitespaces)).flatMap { $0 > 0 ? $0 : nil }
        engine.patchList(list.id, ["wipLimit": n.map(JSONValue.num) ?? .null])
        dismiss()
        toasts.push(Toast(tone: .success, title: n.map { "Limit set to \($0)" } ?? "Limit removed"))
    }
}

struct ListIdleDialog: View {
    let list: Doc
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""

    var body: some View {
        TKDialog("Flag idle tasks in " + list.string("name"), description: "Tasks that sit in this list longer than this show how long they have waited, and cards nobody has touched for a while fade a little. Leave empty to turn it off.") {
            TKInput("Flag tasks idle for more than (days)", placeholder: "5", text: $draft, onSubmit: save).keyboardType(.numberPad)
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Save", variant: .primary, fullWidth: true, action: save)
        }
        .onAppear { draft = list.int("staleDays").map(String.init) ?? "" }
    }

    private func save() {
        let n = Int(draft.trimmingCharacters(in: .whitespaces)).flatMap { $0 > 0 ? min(365, $0) : nil }
        engine.patchList(list.id, ["staleDays": n.map(JSONValue.num) ?? .null])
        dismiss()
        toasts.push(Toast(tone: .success, title: n.map { "Flagging tasks idle for more than " + boardPlural($0, "day") } ?? "Idle flag turned off"))
    }
}

struct BoardDuplicateDialog: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TKDialog("Duplicate " + board.string("name"), description: "Comments aren’t copied.") {
            EmptyView()
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Structure only") { copy(false) }.fixedSize()
            TKButton("Include tasks", variant: .primary) { copy(true) }.fixedSize()
        }
    }

    private func copy(_ tasks: Bool) {
        let id = engine.duplicateBoard(board.id, withTasks: tasks)
        dismiss()
        toasts.push(Toast(tone: .success, title: "Board duplicated"))
        router.go(.board(id, view: nil))
    }
}

struct BoardCategoryDialog: View {
    let board: Doc
    let show: (BoardDialog?) -> Void
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var pick = ""

    var body: some View {
        let cats = SidebarModel.categories(engine.state)
        TKDialog("Move to category", description: "Shown in everyone’s sidebar.") {
            BoardField("Category", width: 260) {
                TKSelect(options: [("", "Boards (no category)")] + cats.map { ($0.id, $0.string("name")) } + [("__new", "New category…")], selection: $pick)
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Move", variant: .primary, fullWidth: true) {
                dismiss()
                if pick != current { engine.placeBoard(board.id, category: pick.isEmpty ? nil : pick, toasts: toasts) }
            }
        }
        .onAppear { pick = current }
        .onChange(of: pick) { _, v in if v == "__new" { show(.newCategory(board: board.id)) } }
    }

    private var current: String { board.str("categoryId").flatMap { engine.state.categories[$0] != nil ? $0 : nil } ?? "" }
}

struct NewCategoryDialog: View {
    let board: String?
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var error: String?

    var body: some View {
        TKDialog("New category", description: board.flatMap { engine.state.boards[$0] }.map { $0.string("name") + " moves into it. Everyone in the workspace sees the category." }
                 ?? "Group boards in the sidebar. Everyone in the workspace sees it; drag boards in.") {
            TKInput("Name", placeholder: "Marketing", text: $name, error: error, onSubmit: save)
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Create category", variant: .primary, fullWidth: true, action: save)
        }
    }

    private func save() {
        let v = String(name.trimmingCharacters(in: .whitespaces).prefix(100))
        if v.isEmpty { error = "Name the category"; return }
        dismiss()
        if engine.createCategory(v, with: board) != nil { toasts.push(Toast(tone: .success, title: v + " created")) }
    }
}

struct SaveFilterDialog: View {
    let board: Doc
    let filters: BoardFilters
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var error: String?

    var body: some View {
        TKDialog("Save filter", description: "Everyone on this board can apply it from Saved filters.") {
            TKInput("Name", placeholder: "My open bugs", text: $name, error: error, onSubmit: save)
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Save filter", variant: .primary, fullWidth: true, action: save)
        }
    }

    private func save() {
        let n = name.trimmingCharacters(in: .whitespaces)
        if n.isEmpty { error = "Name the filter"; return }
        let f: Doc = ["id": .string(UID.make("sf")), "name": .string(n), "filters": filters.json, "q": .string(filters.q), "ownerId": .string(engine.state.userId)]
        engine.patchBoard(board.id, ["savedFilters": .docs(board.docs("savedFilters") + [f])])
        dismiss()
        toasts.push(Toast(tone: .success, title: n + " saved"))
    }
}

/// A task on a calendar day (`quickTaskOn`).
struct CalendarAddDialog: View {
    let board: Doc
    let day: String
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var list = ""

    var body: some View {
        TKDialog("New task on " + T.fmtLong(day)) {
            VStack(spacing: 16) {
                TKInput("Title", placeholder: "What needs doing?", text: $title, onSubmit: save)
                BoardField("List", width: 260) {
                    TKSelect(options: board.strings("listOrder").compactMap { id in engine.state.lists[id].map { (id, $0.string("name")) } }, selection: $list)
                }
            }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Create task", variant: .primary, fullWidth: true, action: save).disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
        }
        .onAppear { list = board.strings("listOrder").first ?? "" }
    }

    private func save() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty || list.isEmpty { return }
        engine.addTask(board: board.id, list: list, title: t, extra: ["dueDate": .string(day)])
        dismiss()
        toasts.push(Toast(tone: .success, title: "Task created on " + T.fmtLong(day)))
    }
}

/// "Set a date" on an unscheduled card (`quickDateFor`), with the calendar instead of a typed date.
struct TaskDateDialog: View {
    let task: Doc
    let show: (BoardDialog?) -> Void
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss
    @State private var iso = T.todayISO()

    var body: some View {
        TKDialog("Set a date") {
            TKDatePicker(value: iso) { iso = $0 }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            TKButton("Save date", variant: .primary, fullWidth: true) {
                if engine.repeats(task) { show(.series(task: task.id, day: iso)) } else { dismiss(); engine.reschedule(task.id, to: iso, toasts: toasts) }
            }
        }
    }
}

extension Engine {
    /// The task belongs to a schedule that still exists, so moving it asks about the series.
    func repeats(_ t: Doc) -> Bool { t.str("seriesId").map { state.series[$0] != nil } ?? false }
}

/// A repeating task dropped on another day: this one, or the schedule too (`rescheduleTask`).
struct SeriesMoveDialog: View {
    let taskId: String
    let day: String
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TKDialog("Reschedule this occurrence or the series?", description: "Only this occurrence moves.") {
            VStack(spacing: 8) {
                TKButton("This and future", variant: .primary, fullWidth: true) { dismiss(); engine.reschedule(taskId, to: day, series: true, toasts: toasts) }
                TKButton("This occurrence", fullWidth: true) { dismiss(); engine.reschedule(taskId, to: day, toasts: toasts) }
                TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }
            }
        }
    }
}
