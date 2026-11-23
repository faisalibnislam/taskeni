import AppKit
import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

// Pieces shared by the workspace pages (Team, a person's 1:1 page, Reports, Activity, Analytics,
// Timesheet, Workload): the scrolling card page, adaptive card grids, rows, tags, bars, task
// popovers, the board scope picker and CSV export. Mac sizes; Taskeni's palette.

// MARK: - Page and layout

/// A page of cards on the grouped background, centred and width-limited on wide windows.
struct WorkspacePage<Content: View>: View {
    var maxWidth: CGFloat = 1200
    @ViewBuilder var content: Content

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(.horizontal, 24)
            .padding(.vertical, 20)
            .frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
        }
        .groupedPage()
    }
}

/// Cards in as many columns as fit (a dashboard), each at least `minimum` wide.
struct CardGrid<Content: View>: View {
    var minimum: CGFloat = 380
    @ViewBuilder var content: Content

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: 16, alignment: .top)], alignment: .leading, spacing: 16) {
            content
        }
    }
}

/// Two columns side by side when they fit, else stacked.
struct TeamPair<Leading: View, Trailing: View>: View {
    var minColumn: CGFloat = 360
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 16) { leading }.frame(minWidth: minColumn, maxWidth: .infinity)
                VStack(spacing: 16) { trailing }.frame(minWidth: minColumn, maxWidth: .infinity)
            }
            VStack(spacing: 16) {
                leading
                trailing
            }
        }
    }
}

/// The card's small explanatory line under its header.
struct TeamCaption: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.footnote).foregroundStyle(Palette.secondary)
    }
}

/// A card's quiet empty line ("Nothing is blocked.").
struct TeamEmptyLine: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.callout).foregroundStyle(Palette.secondary)
            .frame(maxWidth: .infinity, minHeight: 28, alignment: .leading)
    }
}

/// "Show 20 more" under a long list in a card.
struct TeamMoreButton: View {
    let title: String
    let action: () -> Void
    init(_ title: String, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }
    var body: some View {
        Button { Motion.perform { action() } } label: {
            Text(title).font(.callout.weight(.medium)).frame(maxWidth: .infinity, minHeight: 26)
        }
        .buttonStyle(.borderless)
    }
}

/// A divider between rows in a card.
struct TeamDivider: View {
    var body: some View { Divider().overlay(Palette.separator) }
}

/// A clickable row inside a card: full width, a hover wash.
struct TeamRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minHeight: Metrics.touch)
            .contentShape(Rectangle())
            .padding(.horizontal, 6)
            .rowHighlight()
            .padding(.horizontal, -6)
            .opacity(configuration.isPressed ? 0.7 : 1)
    }
}

extension ButtonStyle where Self == TeamRowStyle {
    static var teamRow: TeamRowStyle { TeamRowStyle() }
}

/// A card with a header (title, caption, trailing controls) and content.
struct WorkspaceCard<Trailing: View, Content: View>: View {
    let title: String
    var icon: String? = nil
    var caption: String? = nil
    @ViewBuilder var trailing: Trailing
    @ViewBuilder var content: Content

    init(_ title: String, icon: String? = nil, caption: String? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() }, @ViewBuilder content: () -> Content) {
        self.title = title
        self.icon = icon
        self.caption = caption
        self.trailing = trailing()
        self.content = content()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            VStack(alignment: .leading, spacing: 3) {
                CardHeader(title, icon: icon) { trailing }
                if let caption { TeamCaption(caption) }
            }
            content
        }
        .card()
    }
}

// MARK: - Tags, bars and numbers

/// A small capsule with text on a wash (band, health, "Juggling").
struct TeamTag: View {
    let text: String
    let ink: Color
    let fill: Color

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(fill, in: Capsule())
            .fixedSize()
    }
}

/// How a person did over the period (src/shared/team.ts bands).
enum TeamBand {
    static let order = ["support", "track", "great", "new"]

    static func label(_ b: String) -> String {
        switch b {
        case "support": String(localized: "Needs support")
        case "great": String(localized: "Doing great")
        case "new": String(localized: "Not enough to judge")
        default: String(localized: "On track")
        }
    }

    static func rule(_ b: String) -> String {
        switch b {
        case "support": String(localized: "Under 60% on time, or 3 or more overdue now")
        case "great": String(localized: "90% or more on time, and nothing overdue now")
        case "new": String(localized: "Fewer than 5 tasks due in this period")
        default: String(localized: "Between the other two")
        }
    }

    static func look(_ b: String) -> (ink: Color, fill: Color, bar: Color) {
        switch b {
        case "support": (Palette.danger, Palette.dangerFill, Palette.danger)
        case "great": (Palette.success, Palette.successFill, Palette.success)
        case "new": (Palette.secondary, Palette.raised, Palette.tertiary)
        default: (Palette.info, Palette.infoFill, Palette.info)
        }
    }

    /// Sort rank: who needs attention first.
    static func rank(_ b: String) -> Int { order.firstIndex(of: b) ?? 4 }
}

struct TeamBandTag: View {
    let band: String
    var body: some View {
        let l = TeamBand.look(band)
        TeamTag(text: TeamBand.label(band), ink: l.ink, fill: l.fill)
    }
}

/// A board's health: at risk, needs attention, on track, all done.
enum TeamHealth {
    static func look(_ s: String) -> (label: String, ink: Color, fill: Color, rank: Int) {
        switch s {
        case "risk": (String(localized: "At risk"), Palette.danger, Palette.dangerFill, 0)
        case "attention": (String(localized: "Needs attention"), Palette.warning, Palette.warningFill, 1)
        case "done": (String(localized: "All done"), Palette.success, Palette.successFill, 3)
        default: (String(localized: "On track"), Palette.success, Palette.successFill, 2)
        }
    }
}

struct TeamHealthTag: View {
    let status: String
    var body: some View {
        let l = TeamHealth.look(status)
        TeamTag(text: l.label, ink: l.ink, fill: l.fill)
    }
}

/// A horizontal bar on a track, with an optional marker (an estimate line).
struct TeamBar: View {
    let fraction: Double
    var color: Color = Palette.data[1]
    var marker: Double? = nil
    var height: CGFloat = 7

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(Palette.track)
                Capsule().fill(color).frame(width: max(fraction > 0 ? height : 0, g.size.width * min(max(fraction, 0), 1)))
                if let marker {
                    Rectangle().fill(Palette.ink).frame(width: 2, height: height + 6)
                        .offset(x: g.size.width * min(max(marker, 0), 1) - 1)
                }
            }
            .frame(maxHeight: .infinity)
        }
        .frame(height: height + 6)
        .accessibilityHidden(true)
    }
}

/// A big number with its label and a detail line, for stat grids.
struct TeamStat: View {
    let label: String
    let value: String
    var detail: String? = nil
    var tone: Color = Palette.ink

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label).font(.callout).foregroundStyle(Palette.secondary)
            Text(value).font(.bigNumber(.title)).foregroundStyle(tone).monospacedDigit()
            if let detail { Text(detail).font(.footnote).foregroundStyle(Palette.secondary) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(Palette.raised, in: ConcentricRectangle())
        .accessibilityElement(children: .combine)
    }
}

enum TeamFormat {
    /// "12m" or "1.5h", as the web's fmtMin.
    static func minutes(_ m: Double) -> String {
        if m >= 60 {
            let h = (m / 60 * 10).rounded() / 10
            return h == h.rounded() ? "\(Int(h))h" : "\(h)h"
        }
        return "\(Int(m.rounded()))m"
    }

    /// "1h 30m", "45m", "0m": the web's fmtMinutes (Timesheet).
    static func duration(_ m: Double) -> String {
        let r = Int(m.rounded())
        if r == 0 { return "0m" }
        let h = abs(r) / 60, mm = abs(r) % 60
        return (r < 0 ? "−" : "") + (h > 0 ? "\(h)h" : "") + (h > 0 && mm > 0 ? " " : "") + (mm > 0 ? "\(mm)m" : "")
    }

    /// Hours with at most one decimal: 90 → "1.5".
    static func hours(_ m: Double) -> String {
        let h = (m / 60 * 10).rounded() / 10
        return h == h.rounded() ? String(Int(h)) : String(h)
    }

    static func first(_ name: String) -> String { String(name.split(separator: " ").first ?? Substring(name)) }

    static func percent(_ rate: Double?) -> String { rate.map { "\(Int(($0 * 100).rounded()))%" } ?? "—" }

    /// Every word of the query appears in the text (case-insensitive).
    static func matches(_ query: String, _ text: String) -> Bool {
        let words = query.lowercased().split(separator: " ")
        guard !words.isEmpty else { return true }
        let t = text.lowercased()
        return words.allSatisfy { t.contains($0) }
    }
}

// MARK: - Tasks

/// A task as the workspace pages list it, from any model (Team, Analytics, Workload, Timesheet).
struct WorkspaceTask: Identifiable, Hashable {
    let id: String
    let key: String
    let title: String
    var detail: String = ""
    var dueDate: String? = nil
    var done = false
    var priority = "none"
    var assignees: [String] = []
}

extension WorkspaceTask {
    @MainActor init(_ t: TeamScreen.TaskRow) {
        self.init(id: t.id, key: t.key, title: t.title, detail: "\(t.key) · \(TeamStore.shared.boardName(t.boardId))",
                  dueDate: t.dueDate, done: t.done, priority: t.priority,
                  assignees: t.assigneeIds.map { TeamStore.shared.profile($0).name })
    }
}

/// What a task row offers on right-click: open it, open it as a page, copy its key.
struct WorkspaceTaskMenu: View {
    let key: String
    @Environment(Router.self) private var router

    var body: some View {
        Button("Show in Task Panel") { router.openTask(key) }
        Button("Open") { router.openTaskPage(key) }
        Divider()
        Button { Clipboard.copy(key) } label: { Label("Copy Key", lucide: "copy") }
    }
}

/// A task in a workspace card: name, "KEY · Board · List" (or a custom detail), due date, and
/// trailing controls. Click shows it in the task panel; double-click opens its page.
struct TeamTaskLine<Trailing: View>: View {
    let task: TeamScreen.TaskRow
    var detail: String? = nil
    var detailTone: Color = Palette.secondary
    let today: String
    @ViewBuilder var trailing: Trailing
    @Environment(Router.self) private var router

    init(_ task: TeamScreen.TaskRow, detail: String? = nil, detailTone: Color = Palette.secondary, today: String, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.task = task
        self.detail = detail
        self.detailTone = detailTone
        self.today = today
        self.trailing = trailing()
    }

    var body: some View {
        HStack(spacing: 8) {
            Button {
                router.openTask(task.key)
            } label: {
                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title).font(.taskNameSmall).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                    HStack(spacing: 8) {
                        Text(detail ?? "\(task.key) · \(TeamStore.shared.boardName(task.boardId)) · \(task.list)")
                            .font(.footnote).foregroundStyle(detailTone)
                        if !task.done { DueBadge(status: DueStatus(due: task.dueDate, today: today)) }
                    }
                }
                .padding(.vertical, 5)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.teamRow)
            .simultaneousGesture(TapGesture(count: 2).onEnded { router.openTaskPage(task.key) })
            .contextMenu { WorkspaceTaskMenu(key: task.key) }
            .accessibilityHint("Shows the task in the task panel")
            .accessibilityAction(named: "Open") { router.openTaskPage(task.key) }
            trailing
        }
    }
}

/// The tasks behind a number, in a popover: click one to show it in the task panel.
struct TaskSetPopover: View {
    let title: String
    let tasks: [WorkspaceTask]
    var today: String = AppState.shared.today
    @State private var query = ""
    @Environment(Router.self) private var router

    var body: some View {
        let shown = tasks.filter { TeamFormat.matches(query, $0.title + " " + $0.key + " " + $0.detail) }
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.headline).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
                Spacer()
                Text(tasks.count == 1 ? String(localized: "1 task") : String(localized: "\(tasks.count) tasks"))
                    .font(.footnote).foregroundStyle(Palette.secondary).monospacedDigit()
            }
            if tasks.count > 8 {
                TextField("Search these tasks", text: $query)
                    .textFieldStyle(.roundedBorder)
                    .controlSize(.small)
            }
            if shown.isEmpty {
                TeamEmptyLine(tasks.isEmpty ? String(localized: "Nothing here.") : String(localized: "No tasks match."))
            } else {
                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 0) {
                        ForEach(shown) { t in
                            Button { router.openTask(t.key) } label: { row(t) }
                                .buttonStyle(.teamRow)
                                .simultaneousGesture(TapGesture(count: 2).onEnded { router.openTaskPage(t.key) })
                                .contextMenu { WorkspaceTaskMenu(key: t.key) }
                                .accessibilityIdentifier("taskset.\(t.key)")
                        }
                    }
                }
                .frame(maxHeight: 380)
                .scrollBounceBehavior(.basedOnSize)
            }
        }
        .padding(14)
        .frame(width: 380)
    }

    private func row(_ t: WorkspaceTask) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Icon(t.done ? "circle-check" : "circle", size: 13, relativeTo: .body)
                .foregroundStyle(t.done ? Palette.success : Palette.tertiary)
            VStack(alignment: .leading, spacing: 2) {
                Text(t.title).font(.taskNameSmall).foregroundStyle(t.done ? Palette.secondary : Palette.ink)
                    .strikethrough(t.done, color: Palette.tertiary)
                    .multilineTextAlignment(.leading)
                HStack(spacing: 8) {
                    Text(t.detail.isEmpty ? t.key : t.detail).font(.footnote).foregroundStyle(Palette.secondary).lineLimit(1)
                    DueBadge(status: DueStatus(due: t.dueDate, done: t.done, today: today))
                    PriorityFlag(priority: t.priority)
                }
            }
            Spacer(minLength: 4)
            if !t.assignees.isEmpty { AvatarStack(names: t.assignees, size: 18) }
        }
        .padding(.vertical, 5)
        .frame(maxWidth: .infinity, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// "Nudge Marco about this": notifies the assignee.
struct TeamNudgeButton: View {
    let task: TeamScreen.TaskRow
    var disabled = false

    var body: some View {
        let store = TeamStore.shared
        let names = task.assigneeIds.filter { $0 != store.screen?.me }.map { TeamFormat.first(store.profile($0).name) }
        let label = String(localized: "Nudge \(names.first ?? String(localized: "the assignee")) about this")
        Button {
            TeamActions.nudge(task)
        } label: {
            Image(lucide: "bell", size: 15)
                .frame(width: Metrics.touch, height: Metrics.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .disabled(disabled || !store.canNudge(task))
        .help(label)
        .accessibilityLabel(label)
    }
}

/// A person's picture and name; click opens their 1:1 page.
struct TeamPersonButton: View {
    let userId: String
    var size: CGFloat = 24
    @Environment(Router.self) private var router

    var body: some View {
        let p = TeamStore.shared.profile(userId)
        Button {
            router.openPerson(userId)
        } label: {
            HStack(spacing: 8) {
                Avatar(name: p.name, color: p.color, image: p.avatar, size: size)
                Text(p.name).font(.callout.weight(.semibold)).foregroundStyle(Palette.ink)
            }
        }
        .buttonStyle(.plain)
        .help(String(localized: "Open \(p.name)'s 1:1 page"))
        .accessibilityHint(String(localized: "Opens \(p.name)'s 1:1 page"))
    }
}

/// An icon-only button in a row (Reassign, Set date) that opens a popover.
struct RowIconButton: View {
    let icon: String
    let label: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Image(lucide: icon, size: 15)
                .frame(width: Metrics.touch, height: Metrics.touch)
                .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .help(label)
        .accessibilityLabel(label)
    }
}

// MARK: - Pickers

/// Pick a person from a searchable list (Assign, Reassign).
struct PersonPickerPopover: View {
    let title: String
    let people: [TKPickPerson]
    let pick: (TKPickPerson) -> Void
    @State private var query = ""
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let shown = people.filter { TeamFormat.matches(query, $0.name + " " + ($0.detail ?? "")) }
        VStack(alignment: .leading, spacing: 8) {
            Text(title).font(.headline)
            TextField("Find a person", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($focused)
                .onSubmit { if let first = shown.first { choose(first) } }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    if shown.isEmpty { TeamEmptyLine(String(localized: "No one matches.")) }
                    ForEach(shown) { p in
                        Button { choose(p) } label: {
                            HStack(spacing: 8) {
                                Avatar(name: p.name, color: p.color, image: p.avatar, size: 22)
                                VStack(alignment: .leading, spacing: 0) {
                                    Text(p.name).font(.callout).foregroundStyle(Palette.ink)
                                    if let d = p.detail, !d.isEmpty { Text(d).font(.caption).foregroundStyle(Palette.secondary) }
                                }
                                Spacer()
                            }
                            .padding(.vertical, 3)
                        }
                        .buttonStyle(.teamRow)
                    }
                }
            }
            .frame(maxHeight: 280)
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(14)
        .frame(width: 280)
        .onAppear { focused = true }
    }

    private func choose(_ p: TKPickPerson) {
        pick(p)
        dismiss()
    }
}

/// Pick a due date (Missing details → Set date).
struct DueDatePopover: View {
    let title: String
    let today: String
    let pick: (String) -> Void
    @State private var date = Date()
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(title).font(.headline)
            HStack(spacing: 6) {
                Button("Today") { choose(today) }
                Button("Tomorrow") { choose(DueText.add(1, to: today)) }
                Button("Next Week") { choose(DueText.nextWeek(from: today)) }
            }
            .controlSize(.small)
            DatePicker("Due date", selection: $date, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { dismiss() }
                Button("Set Date") { choose(DueText.local(date)) }
                    .buttonStyle(.prominent)
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(14)
        .onAppear { date = DueText.pickerDate(today) ?? Date() }
    }

    private func choose(_ iso: String) {
        pick(iso)
        dismiss()
    }
}

/// The boards a page covers (Team and Analytics share it, as the web's Home scope): all, or the
/// ones picked. A toolbar button with a searchable checklist in a popover; changes apply at once.
struct BoardScopeButton: View {
    struct Item: Identifiable, Hashable {
        let id: String
        let name: String
        var icon: String? = nil
        var color: String? = nil
    }

    let boards: [Item]
    let selected: [String]
    /// Team and the 1:1 pages: the period is in the same popover, and in the button's title.
    var includesPeriod = false
    @Binding var open: Bool
    let apply: ([String]) -> Void

    var body: some View {
        let label = Self.label(selected, names: Dictionary(boards.map { ($0.id, $0.name) }, uniquingKeysWith: { a, _ in a }))
        let title = includesPeriod ? "\(TeamStore.shared.periodLabel.localizedCapitalized) · \(label)" : label
        Button { open.toggle() } label: {
            Label { Text(title) } icon: { Image(lucide: includesPeriod ? "sliders-horizontal" : "columns-3") }
                .labelStyle(.titleAndIcon)
        }
        .help(includesPeriod ? "Choose the period and the boards this page covers" : "Choose which boards this page covers")
        .accessibilityLabel(includesPeriod ? String(localized: "Period and boards: \(title)") : String(localized: "Boards: \(label)"))
        .accessibilityIdentifier("workspace.boards")
        .popover(isPresented: $open, arrowEdge: .bottom) {
            BoardScopeList(boards: boards, selected: Set(selected), includesPeriod: includesPeriod, apply: apply)
        }
    }

    /// "All boards", the one board's name, or "3 boards".
    static func label(_ ids: [String], names: [String: String]) -> String {
        let live = ids.filter { names[$0] != nil }
        if live.isEmpty { return String(localized: "All Boards") }
        if live.count == 1 { return names[live[0]] ?? "" }
        return String(localized: "\(live.count) Boards")
    }

    /// The boards Team and Analytics can cover: the workspace's, with any on the Team screen.
    @MainActor static var workspaceBoards: [Item] {
        let state = AppState.shared
        let fromScreen = TeamStore.shared.screen?.boards.map { Item(id: $0.id, name: $0.name, icon: $0.icon, color: $0.colorHex) } ?? []
        let fromHome = (state.home?.boards ?? []).map { Item(id: $0.id, name: $0.name, icon: $0.icon, color: $0.colorHex) }
        let fromState = state.boards.map { Item(id: $0.id, name: $0.name, icon: $0.icon, color: $0.colorHex) }
        let fromAnalytics = AnalyticsModel.shared.store.visibleBoards.map { Item(id: $0.id, name: $0.name, icon: $0.icon, color: $0.color) }
        var seen = Set<String>()
        return (fromHome + fromState + fromScreen + fromAnalytics).filter { seen.insert($0.id).inserted }
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }
}

private struct BoardScopeList: View {
    let boards: [BoardScopeButton.Item]
    @State private var selected: Set<String>
    let includesPeriod: Bool
    let apply: ([String]) -> Void
    @State private var query = ""

    init(boards: [BoardScopeButton.Item], selected: Set<String>, includesPeriod: Bool, apply: @escaping ([String]) -> Void) {
        self.boards = boards
        _selected = State(initialValue: selected)
        self.includesPeriod = includesPeriod
        self.apply = apply
    }

    var body: some View {
        let shown = boards.filter { TeamFormat.matches(query, $0.name) }
        VStack(alignment: .leading, spacing: 8) {
            if includesPeriod {
                Text("Period").font(.headline)
                TeamPeriodPicker().labelsHidden()
                Divider()
                Text("Boards").font(.headline)
            }
            TextField("Find a board", text: $query)
                .textFieldStyle(.roundedBorder)
                .accessibilityIdentifier("teamBoards.search")
            Toggle(isOn: Binding(get: { selected.isEmpty }, set: { if $0 { set([]) } })) {
                HStack {
                    Text("All Boards")
                    Spacer()
                    Text("\(boards.count)").foregroundStyle(Palette.secondary).monospacedDigit()
                }
            }
            .toggleStyle(.checkbox)
            Divider()
            ScrollView {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(shown) { b in
                        Toggle(isOn: Binding(get: { selected.contains(b.id) }, set: { on in
                            var s = selected
                            if on { s.insert(b.id) } else { s.remove(b.id) }
                            set(s)
                        })) {
                            HStack(spacing: 8) {
                                BoardTile(id: b.id, icon: b.icon, color: b.color, size: 20)
                                Text(b.name)
                            }
                        }
                        .toggleStyle(.checkbox)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 300)
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(14)
        .frame(width: 280)
    }

    private func set(_ s: Set<String>) {
        selected = s
        apply(boards.map(\.id).filter(s.contains))
    }
}

/// The period Team and the 1:1 pages cover, as a toolbar menu.
struct TeamPeriodPicker: View {
    var body: some View {
        Picker("Period", selection: Binding(get: { TeamStore.shared.days }, set: { TeamStore.shared.days = $0 })) {
            ForEach(TeamStore.periods, id: \.days) { p in Text("Last \(p.label.localizedCapitalized)").tag(p.days) }
        }
        .pickerStyle(.menu)
        .fixedSize()
        .help("The period these numbers cover")
        .accessibilityIdentifier("team.period")
    }
}

// MARK: - CSV

/// Saves rows as a CSV file the user names (RFC 4180 with a BOM, CRLF, formula-safe cells).
@MainActor
enum WorkspaceCSV {
    static func save(name: String, rows: [[String]]) {
        let panel = NSSavePanel()
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.nameFieldStringValue = name.replacing(/[^\w.-]+/, with: "-") + ".csv"
        panel.canCreateDirectories = true
        panel.isExtensionHidden = false
        let text = ReportsCSV.make(rows)
        let write: (URL) -> Void = { url in
            do {
                try Data(text.utf8).write(to: url, options: .atomic)
                AppState.shared.toast = ToastMessage(text: String(localized: "Saved \(url.lastPathComponent)"), icon: "download")
            } catch {
                AppState.shared.toast = ToastMessage(text: String(localized: "Couldn't save the file. \(error.localizedDescription)"), isError: true)
            }
        }
        if let window = NSApp.keyWindow {
            panel.beginSheetModal(for: window) { r in if r == .OK, let url = panel.url { write(url) } }
        } else if panel.runModal() == .OK, let url = panel.url {
            write(url)
        }
    }
}

// MARK: - Actions

/// The Team page's edits. On the sample data (`--demo-data`) they only say what would happen.
@MainActor
enum TeamActions {
    static var isDemo: Bool {
        #if DEBUG
        AppState.shared.isDemo
        #else
        false
        #endif
    }

    static func nudge(_ t: TeamScreen.TaskRow) {
        if isDemo {
            let names = t.assigneeIds.filter { $0 != TeamStore.shared.screen?.me }.map { TeamFormat.first(TeamStore.shared.profile($0).name) }
            AppState.shared.toast = ToastMessage(text: String(localized: "Nudge sent. \(names.joined(separator: ", ")) will see it in Notifications."), icon: "bell")
            return
        }
        TeamStore.shared.nudge(t)
    }

    static func reassign(_ t: TeamScreen.TaskRow, from: String?, to: String) {
        if isDemo {
            AppState.shared.toast = ToastMessage(text: String(localized: "Assigned to \(TeamFormat.first(TeamStore.shared.profile(to).name))"), icon: "user")
            return
        }
        TeamStore.shared.reassign(t, from: from, to: to)
    }

    static func setDue(_ t: TeamScreen.TaskRow, _ iso: String) {
        if isDemo {
            AppState.shared.toast = ToastMessage(text: String(localized: "Due \(AClock.short(iso))"), icon: "calendar")
            return
        }
        TeamStore.shared.setDue(t, iso)
    }

    static func load(force: Bool) async {
        #if DEBUG
        if isDemo { TeamDemo.prepare(); return }
        #endif
        await TeamStore.shared.load(force: force)
    }

    static func brief() async {
        #if DEBUG
        if isDemo { await TeamDemo.brief(); return }
        #endif
        await TeamStore.shared.brief()
    }

    /// Sets the boards Team and Analytics cover (one shared scope).
    static func setBoards(_ ids: [String]) {
        AnalyticsModel.shared.scope = ids
    }
}


// MARK: - Refresh

extension View {
    /// ⇧⌘R reloads the page, without a toolbar button (pages with full toolbars).
    func refreshShortcut(_ action: @escaping () async -> Void) -> some View {
        background {
            Button("Refresh") { Task { await action() } }
                .keyboardShortcut("r", modifiers: [.command, .shift])
                .opacity(0)
                .frame(width: 0, height: 0)
                .accessibilityHidden(true)
        }
    }
}
