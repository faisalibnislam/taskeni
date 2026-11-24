import SwiftUI
import TaskeniKit
import UserNotifications

// Small pieces Home's cards share: number formats, the track-record bands, board health, the
// converters from Home's own task rows to `TaskSummary`, the card chrome and the rows inside
// cards (click shows a task in the window's panel, double-click opens its page).

/// Formats and lookups for Home's cards. No views.
enum HomeFormat {
    /// "12m", "1.5h", "2h" (the web's fmtMinutes).
    static func minutes(_ m: Int) -> String {
        if m >= 60 {
            let h = (Double(m) / 60 * 10).rounded() / 10
            return h == h.rounded() ? String(localized: "\(Int(h))h") : String(localized: "\(h.formatted(.number.precision(.fractionLength(1))))h")
        }
        return String(localized: "\(m)m")
    }

    /// A track-record band's name and the rule behind it.
    static func band(_ b: String) -> (label: String, rule: String, color: Color) {
        switch b {
        case "support": (String(localized: "Needs support"), String(localized: "Under 60% on time, or 3 or more overdue now"), Palette.danger)
        case "great": (String(localized: "Doing great"), String(localized: "90% or more on time, and nothing overdue now"), Palette.success)
        case "new": (String(localized: "Not enough to judge"), String(localized: "Fewer than 5 tasks due in this period"), Palette.secondary)
        default: (String(localized: "On track"), String(localized: "Between the other two"), Palette.ink)
        }
    }

    /// A board's health: risk, attention or good.
    static func health(_ s: String) -> (label: String, ink: Color, fill: Color) {
        switch s {
        case "risk": (String(localized: "At risk"), Palette.danger, Palette.dangerFill)
        case "attention": (String(localized: "Needs attention"), Palette.warning, Palette.warningFill)
        default: (String(localized: "On track"), Palette.success, Palette.successFill)
        }
    }

    /// "Tue" for a "yyyy-MM-dd" day (UTC, as due dates are).
    static func weekday(_ iso: String) -> String {
        guard let d = DueText.date(iso) else { return iso }
        return d.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: "UTC")!).weekday(.abbreviated))
    }

    /// The day of the month of a "yyyy-MM-dd" day.
    static func dayOfMonth(_ iso: String) -> String {
        String(Int(iso.suffix(2)) ?? 0)
    }

    /// A person's first name from their id (for "Holding up … for Dana").
    @MainActor static func firstName(_ id: String) -> String? {
        fullName(id)?.split(separator: " ").first.map(String.init)
    }

    @MainActor static func fullName(_ id: String) -> String? {
        AccountStore.shared.users[id]?.name ?? AppState.shared.people.first { $0.id == id }?.name
    }

    /// One of Home's own task rows as a `TaskSummary`, so it can use the shared row and actions.
    @MainActor static func summary(_ t: MyHomeData.TaskRow) -> TaskSummary {
        TaskSummary(id: t.id, key: t.key, title: t.title, board: t.board, boardId: t.boardId, list: t.list,
                    assignees: t.assigneeIds.compactMap(fullName), priority: t.priority ?? "none",
                    dueDate: t.dueDate, dueTime: t.dueTime, done: t.done)
    }

    /// Home's task lists by the Your Tasks tab: overdue, due soon (today and the next 7 days), no
    /// date, or all three (later tasks with a date aren't on Home, as on the web).
    static func tasks(_ h: HomeData, tab: String) -> [TaskSummary] {
        switch tab {
        case "overdue": h.overdue
        case "soon": h.dueToday + h.upcoming
        case "none": h.later.filter { $0.dueDate == nil }
        default: h.overdue + h.dueToday + h.upcoming + h.later.filter { $0.dueDate == nil }
        }
    }

    /// How many columns Home's cards take at a width: three on a wide window, two on a medium one,
    /// one when narrow or at accessibility text sizes.
    static func columns(width: CGFloat, accessibility: Bool) -> Int {
        if accessibility { return width >= 1100 ? 2 : 1 }
        return width >= 1060 ? 3 : width >= 680 ? 2 : 1
    }
}

/// A due date's look on Home's task deck: a wash, an ink and a phrase ("Overdue · 2 days").
struct HomeDueLook {
    let fill: Color
    let ink: Color
    let chip: String

    init(_ t: TaskSummary, today: String) {
        guard let due = t.dueDate, let days = DueText.days(from: today, to: due) else {
            fill = Palette.raised; ink = Palette.secondary; chip = String(localized: "No due date"); return
        }
        switch days {
        case ..<0:
            fill = Palette.dangerFill; ink = Palette.danger
            chip = -days == 1 ? String(localized: "Overdue · 1 day") : String(localized: "Overdue · \(-days) days")
        case 0:
            fill = Palette.highlightFill; ink = Palette.warning; chip = String(localized: "Due today")
        default:
            fill = Palette.infoFill; ink = Palette.info
            chip = days == 1 ? String(localized: "Due tomorrow") : String(localized: "Due in \(days) days")
        }
    }
}

// MARK: - Card chrome

/// A card's title with an optional "About this card" popover, a note under it, and a trailing
/// control. At accessibility sizes the control moves under the title.
struct HomeCardHeader<Trailing: View>: View {
    let title: String
    var note: String? = nil
    var info: String? = nil
    @ViewBuilder var trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showsInfo = false

    init(_ title: String, note: String? = nil, info: String? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.note = note
        self.info = info
        self.trailing = trailing()
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 4) {
                    Text(title)
                        .font(.body.weight(.semibold))
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    if let info {
                        Button { showsInfo.toggle() } label: {
                            Icon("info", size: 13, relativeTo: .headline)
                                .foregroundStyle(Palette.tertiary)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .help(info)
                        .accessibilityLabel(String(localized: "About \(title)"))
                        .debugModal(delay: 1.5) { if $0 == "home.info", DebugModal.once($0) { showsInfo = true } }
                        .popover(isPresented: $showsInfo, arrowEdge: .bottom) {
                            Text(info)
                                .font(.callout)
                                .foregroundStyle(Palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(12)
                                .frame(width: 260, alignment: .leading)
                        }
                    }
                }
                if let note {
                    Text(note).font(.subheadline).foregroundStyle(Palette.secondary)
                }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            trailing
        }
    }
}

/// A small status capsule ("At risk", "3 unread").
struct HomeTag: View {
    let text: String
    var ink: Color = Palette.secondary
    var fill: Color = Palette.raised

    var body: some View {
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(fill, in: Capsule())
            .lineLimit(1)
            .fixedSize()
    }
}

/// A list of rows inside a card, with hairlines between them.
struct HomeRows<Data: RandomAccessCollection, Row: View>: View where Data.Element: Identifiable {
    let data: Data
    @ViewBuilder var row: (Data.Element) -> Row

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(data) { item in
                if item.id != data.first?.id { Divider().padding(.horizontal, 8) }
                row(item)
            }
        }
        .padding(.horizontal, -8)
    }
}

/// A row inside a card that opens something: content, then a chevron. Hover lights it; a task
/// row is lit while its task is in the window's panel. Double-click runs `open` when given.
struct HomeLinkRow<Content: View>: View {
    var selected = false
    var chevron = true
    let action: () -> Void
    var open: (() -> Void)? = nil
    @ViewBuilder var content: Content

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                content
                Spacer(minLength: 4)
                if chevron {
                    Image(lucide: "chevron-right", size: 13)
                        .foregroundStyle(Palette.tertiary)
                        .accessibilityHidden(true)
                }
            }
            .padding(.vertical, 6)
            .padding(.horizontal, 8)
            .frame(minHeight: Metrics.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .rowHighlight(selected: selected)
        .simultaneousGesture(TapGesture(count: 2).onEnded { open?() })
    }
}

/// A task in a card: the shared task row (completion, details, context menu). A click shows it in
/// the window's panel, a double-click opens its page.
///
/// With keyboard navigation on (System Settings › Keyboard, or Full Keyboard Access), Tab reaches
/// each row like a button: Space shows the task in the panel, Return opens its page, and the card
/// moves between rows with ↑ and ↓.
struct HomeTaskRow: View {
    let task: TaskSummary
    var showsBoard = true
    @Environment(Router.self) private var router

    var body: some View {
        TaskRow(task: task, showsBoard: showsBoard, standalone: true)
            .padding(.horizontal, 8)
            .padding(.vertical, 2)
            .rowHighlight(selected: router.inspectedTask == task.ref)
            .onTapGesture { router.openTask(task.ref) }
            .focusable(interactions: .activate)
            .onKeyPress(.space) { router.openTask(task.ref); return .handled }
            .onKeyPress(.return) { router.openTaskPage(task.ref); return .handled }
            .accessibilityAddTraits(.isButton)
            .accessibilityAction { router.openTask(task.ref) }
    }
}

/// A short message in a card when it has nothing to show.
struct HomeCardEmpty: View {
    let text: String
    var icon: String = "circle-check"

    var body: some View {
        Label {
            Text(text).font(.subheadline).foregroundStyle(Palette.secondary)
        } icon: {
            Icon(icon, size: 15, relativeTo: .subheadline).foregroundStyle(Palette.tertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 36, alignment: .leading)
    }
}

/// A card's shape while its data loads.
struct HomeLoadingCard: View {
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text("Loading this card").font(.body.weight(.semibold))
            Text("A line of details about your work").font(.subheadline)
            Text("Another line of details").font(.subheadline)
        }
        .redacted(reason: .placeholder)
        .frame(minHeight: 140, alignment: .top)
        .homeCard()
        .accessibilityLabel("Loading")
    }
}

extension View {
    /// Home's card: the shared card look, stretched to its row's height when cards sit side by
    /// side (the row is `fixedSize` vertically, so each card fills the tallest one's height).
    func homeCard() -> some View {
        padding(16)
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                    .strokeBorder(Palette.separator, lineWidth: 0.5)
            }
            .containerShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
    }

    /// Names a card for UI tests while keeping its children's own identifiers (an identifier on a
    /// plain container would be copied onto every child).
    func homeCardID(_ id: String) -> some View {
        accessibilityElement(children: .contain).accessibilityIdentifier(id)
    }
}

// MARK: - Inbox on Home

/// What Home's Inbox rows do: open the update's task (marking the card's updates read) and the
/// line an update reads as. The Mac's Inbox has its own actions; these are Home's.
@MainActor
enum HomeInboxActions {
    static func open(_ g: InboxGroup, router: Router) {
        let state = AppState.shared
        let unread = g.items.filter { !$0.read }.map(\.id)
        if !unread.isEmpty { state.setInboxFlag(.read, ids: unread, value: true) }
        let item = g.items.first { !$0.read } ?? g.newest
        if let task = g.task {
            router.openTask(task.key.isEmpty ? task.id : task.key, focus: InboxModel.focus(item))
        } else if item.kind == "team" {
            if let actor = item.actor { router.openPerson(actor.id) } else { router.go(.team) }
        } else {
            router.go(.inbox)
        }
    }

    /// "Marco mentioned you", "Reminder for you", or the server's text.
    static func line(_ n: NotificationItem) -> String {
        let actor = n.actor?.name ?? ""
        guard n.task != nil else { return actor.isEmpty ? n.text : "\(actor) \(n.text)" }
        switch n.kind {
        case "comment": return String(localized: "\(actor) commented")
        case "mention": return String(localized: "\(actor) mentioned you")
        case "assigned": return String(localized: "\(actor) assigned you")
        case "nudge": return String(localized: "\(actor) nudged you about this")
        case "reminder": return String(localized: "Reminder for you")
        case "deadline":
            let t = n.text
            return t.prefix(1).uppercased() + t.dropFirst()
        default: return actor.isEmpty ? n.text : "\(actor) \(n.text)"
        }
    }
}

/// Reads whether notifications are still undecided (the prompt card shows only then).
enum HomeNotifications {
    static func undecided() async -> Bool {
        await UNUserNotificationCenter.current().notificationSettings().authorizationStatus == .notDetermined
    }
}
