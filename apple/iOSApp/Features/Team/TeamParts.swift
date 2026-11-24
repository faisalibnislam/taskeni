import SwiftUI
import TaskeniKit

// Pieces shared by the workspace pages (Team, a person's 1:1 page, Reports, Activity, Analytics):
// the scrolling card page, side-by-side cards on iPad, rows, tags, bars and task sheets.

// MARK: - Page and layout

/// A page of cards on the grouped background, centred and width-limited on iPad.
struct TeamPage<Content: View>: View {
    var maxWidth: CGFloat = 1100
    @ViewBuilder var content: Content
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 16) {
                content
            }
            .padding(.horizontal, hSize == .regular ? 24 : Metrics.pageMargin)
            .padding(.vertical, 12)
            .frame(maxWidth: maxWidth)
            .frame(maxWidth: .infinity)
        }
        .background(Palette.background)
    }
}

/// Two cards side by side on regular width (iPad), stacked on iPhone and at accessibility sizes.
struct TeamPair<Leading: View, Trailing: View>: View {
    @ViewBuilder var leading: Leading
    @ViewBuilder var trailing: Trailing
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        if hSize == .regular && !type.isAccessibilitySize {
            HStack(alignment: .top, spacing: 16) {
                VStack(spacing: 16) { leading }.frame(maxWidth: .infinity)
                VStack(spacing: 16) { trailing }.frame(maxWidth: .infinity)
            }
        } else {
            leading
            trailing
        }
    }
}

/// The card's small explanatory line under its header.
struct TeamCaption: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.footnote).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
    }
}

/// A card's quiet empty line ("Nothing is blocked.").
struct TeamEmptyLine: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text).font(.subheadline).foregroundStyle(Palette.secondary)
            .frame(maxWidth: .infinity, minHeight: Metrics.touch, alignment: .leading)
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
        Button(action: { Motion.perform { action() } }) {
            Text(title).font(.subheadline.weight(.medium)).frame(maxWidth: .infinity, minHeight: Metrics.touch)
        }
        .buttonStyle(.borderless)
    }
}

/// A tappable row inside a card: full width, at least 44pt, with a pressed tint.
struct TeamRowStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .frame(minHeight: Metrics.touch)
            .contentShape(Rectangle())
            .background {
                ConcentricRectangle()
                    .fill(Palette.raised)
                    .opacity(configuration.isPressed ? 1 : 0)
                    .padding(.horizontal, -8)
            }
    }
}

extension ButtonStyle where Self == TeamRowStyle {
    static var teamRow: TeamRowStyle { TeamRowStyle() }
}

/// A divider between rows in a card.
struct TeamDivider: View {
    var body: some View { Divider().overlay(Palette.separator) }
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
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(fill, in: Capsule())
            .fixedSize()
    }
}

/// How a person did over the period (src/shared/team.ts bands).
enum TeamBand {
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
}

struct TeamBandTag: View {
    let band: String
    var body: some View {
        let l = TeamBand.look(band)
        TeamTag(text: TeamBand.label(band), ink: l.ink, fill: l.fill)
    }
}

/// A board's health: at risk, needs attention, on track.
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
    var height: CGFloat = 8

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
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.subheadline).foregroundStyle(Palette.secondary)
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

    static func first(_ name: String) -> String { String(name.split(separator: " ").first ?? Substring(name)) }

    /// Every word of the query appears in the text (case-insensitive).
    static func matches(_ query: String, _ text: String) -> Bool {
        let words = query.lowercased().split(separator: " ")
        guard !words.isEmpty else { return true }
        let t = text.lowercased()
        return words.allSatisfy { t.contains($0) }
    }
}

// MARK: - Tasks

/// A task in a Team card: name, "KEY · Board · List" (or a custom detail), due date, and trailing
/// controls. Tapping it opens the task.
struct TeamTaskLine<Trailing: View>: View {
    let task: TeamScreen.TaskRow
    var detail: String? = nil
    var detailTone: Color = Palette.secondary
    let today: String
    @ViewBuilder var trailing: Trailing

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
                AppState.shared.router.openTask(task.key)
            } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title).font(.taskNameSmall).foregroundStyle(Palette.ink).multilineTextAlignment(.leading)
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { detailText; due }
                        VStack(alignment: .leading, spacing: 3) { detailText; due }
                    }
                }
                .padding(.vertical, 6)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.teamRow)
            .accessibilityHint("Opens the task")
            trailing
        }
    }

    private var detailText: some View {
        Text(detail ?? "\(task.key) · \(TeamStore.shared.boardName(task.boardId)) · \(task.list)")
            .font(.footnote).foregroundStyle(detailTone)
    }

    @ViewBuilder private var due: some View {
        if !task.done { DueBadge(status: DueStatus(due: task.dueDate, today: today)) }
    }
}

/// A named set of tasks behind a number, for a sheet.
struct TeamTaskSet: Identifiable {
    let id = UUID()
    let title: String
    let tasks: [TeamScreen.TaskRow]
}

/// The tasks behind a number, in a sheet. Tapping one closes the sheet and opens it.
struct TeamTaskSetSheet: View {
    let set: TeamTaskSet
    let today: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(set.tasks) { t in
                Button {
                    dismiss()
                    Task {
                        try? await Task.sleep(for: .milliseconds(300))
                        AppState.shared.router.openTask(t.key)
                    }
                } label: {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(t.title).font(.taskNameSmall).foregroundStyle(Palette.ink)
                        HStack(spacing: 8) {
                            Text("\(t.key) · \(TeamStore.shared.boardName(t.boardId))").font(.footnote).foregroundStyle(Palette.secondary)
                            DueBadge(status: DueStatus(due: t.dueDate, done: t.done, today: today))
                        }
                    }
                }
                .cellBackground()
            }
            .groupedSheet()
            .overlay { if set.tasks.isEmpty { EmptyState(String(localized: "Nothing here"), icon: "circle-check") } }
            .navigationTitle(set.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button(role: .close) { dismiss() } } }
        }
        .presentationDetents([.medium, .large])
    }
}

/// "Nudge Marco about this": notifies the assignee.
struct TeamNudgeButton: View {
    let task: TeamScreen.TaskRow
    var disabled = false

    var body: some View {
        let store = TeamStore.shared
        let names = task.assigneeIds.filter { $0 != store.screen?.me }.map { TeamFormat.first(store.profile($0).name) }
        Button {
            TeamActions.nudge(task)
        } label: {
            Image(lucide: "bell", size: 18)
                .frame(minWidth: Metrics.touch, minHeight: Metrics.touch)
        }
        .buttonStyle(.borderless)
        .disabled(disabled || !store.canNudge(task))
        .accessibilityLabel(String(localized: "Nudge \(names.first ?? String(localized: "the assignee")) about this"))
    }
}

/// A person's 44pt "picture + name" button that opens their 1:1 page.
struct TeamPersonButton: View {
    let userId: String
    var size: CGFloat = 28

    var body: some View {
        let p = TeamStore.shared.profile(userId)
        Button {
            AppState.shared.router.openPerson(userId)
        } label: {
            HStack(spacing: 10) {
                Avatar(name: p.name, color: p.color, image: p.avatar, size: size)
                Text(p.name).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
            }
        }
        .buttonStyle(.teamRow)
        .accessibilityHint(String(localized: "Opens \(p.name)'s 1:1 page"))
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
            Haptics.success()
            let names = t.assigneeIds.filter { $0 != TeamStore.shared.screen?.me }.map { TeamFormat.first(TeamStore.shared.profile($0).name) }
            AppState.shared.toast = ToastMessage(text: String(localized: "Nudge sent. \(names.joined(separator: ", ")) will see it in Notifications."), icon: "bell")
            return
        }
        TeamStore.shared.nudge(t)
    }

    static func reassign(_ t: TeamScreen.TaskRow, from: String?, to: String) {
        if isDemo {
            Haptics.success()
            AppState.shared.toast = ToastMessage(text: String(localized: "Assigned to \(TeamFormat.first(TeamStore.shared.profile(to).name))"), icon: "user")
            return
        }
        TeamStore.shared.reassign(t, from: from, to: to)
    }

    static func setDue(_ t: TeamScreen.TaskRow, _ iso: String) {
        if isDemo {
            Haptics.success()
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
}

// MARK: - Board filter

/// The boards a page covers (Team and Analytics share it, as the web's Home scope): all, or the
/// ones picked. A searchable list in a sheet.
struct TeamBoardsSheet: View {
    struct Item: Identifiable, Hashable {
        let id: String
        let name: String
        var icon: String? = nil
        var color: String? = nil
    }

    let boards: [Item]
    @State private var picked: Set<String>
    let done: ([String]) -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    init(boards: [Item], selected: [String], done: @escaping ([String]) -> Void) {
        self.boards = boards
        _picked = State(initialValue: Set(selected))
        self.done = done
    }

    private var shown: [Item] { boards.filter { TeamFormat.matches(query, $0.name) } }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        Haptics.select()
                        picked = []
                    } label: {
                        HStack {
                            Label("All Boards", lucide: "layout-grid").foregroundStyle(Palette.ink)
                            Spacer()
                            Text("\(boards.count)").foregroundStyle(Palette.secondary)
                            if picked.isEmpty { Image(lucide: "check", size: 20, weight: 2.25).foregroundStyle(Palette.accent) }
                        }
                    }
                    .accessibilityAddTraits(picked.isEmpty ? .isSelected : [])
                }
                .cellBackground()
                Section {
                    ForEach(shown) { b in
                        Button {
                            Haptics.select()
                            if picked.contains(b.id) { picked.remove(b.id) } else { picked.insert(b.id) }
                        } label: {
                            HStack(spacing: 12) {
                                BoardTile(id: b.id, icon: b.icon, color: b.color, size: 28)
                                Text(b.name).foregroundStyle(Palette.ink)
                                Spacer()
                                if picked.contains(b.id) { Image(lucide: "check", size: 20, weight: 2.25).foregroundStyle(Palette.accent) }
                            }
                        }
                        .accessibilityAddTraits(picked.contains(b.id) ? .isSelected : [])
                    }
                }
                .cellBackground()
            }
            .groupedSheet()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Find a board"))
            .navigationTitle("Boards")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) {
                        done(boards.map(\.id).filter(picked.contains))
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    /// "All boards", the one board's name, or "3 boards".
    static func label(_ ids: [String], names: [String: String]) -> String {
        let live = ids.filter { names[$0] != nil }
        if live.isEmpty { return String(localized: "All Boards") }
        if live.count == 1 { return names[live[0]] ?? "" }
        return String(localized: "\(live.count) boards")
    }
}
