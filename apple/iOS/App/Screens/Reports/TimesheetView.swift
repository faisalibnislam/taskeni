import SwiftUI
import TaskeniKit

/// Reports → Timesheet (features/reports/Timesheet.jsx): hours per person per day for one week. A
/// number opens the entries behind it; below, each task's estimate against what was logged.
struct TimesheetView: View {
    let boards: [Doc]
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @State private var thisWeek = ""
    @State private var start = ""
    @State private var board = "all"
    @State private var pick: Pick?
    @State private var query = ServerQuery()
    @State private var retry = 0

    /// A person, a day, one cell, or everything.
    struct Pick: Equatable { var userId: String?; var day: String? }

    private static let weekdays = ["Mon", "Tue", "Wed", "Thu", "Fri", "Sat", "Sun"]

    var body: some View {
        let s = engine.state
        let zone = s.workspace?.str("timezone")
        VStack(alignment: .leading, spacing: 0) {
            controls
            if let why = query.failure {
                TKErrorState(title: "Couldn’t load the timesheet", description: why, action: ("Try again", { retry += 1 }))
            } else if query.value == nil {
                TeamLoading(text: "Adding up the hours…")
            } else if let sheet = query.value.flatMap(TimesheetData.init) {
                VStack(spacing: 16) {
                    hours(sheet, zone ?? "UTC")
                    estimates(sheet)
                }
                if sheet.truncated {
                    TKNote("This workspace has more tasks than one timesheet reads, so some time may be missing. Filter by board for exact numbers.").padding(.top, 16)
                }
                TeamMeta("Each entry counts on the day it was logged. Mark entries billable in a task’s Time section. Private boards you aren’t on are never counted.")
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 16)
            } else {
                ReportEmptyCard(icon: "clock", title: "No timesheet yet", text: "Time logged on tasks shows here, per person and day. Start a timer or use Log time on a task.")
            }
        }
        .onAppear {
            guard start.isEmpty else { return }
            thisWeek = TimesheetData.monday(TimesheetData.today(in: zone))
            start = thisWeek
        }
        .following(query, "reports:timesheet", ["wsId": .string(s.currentWorkspaceId ?? ""), "start": .string(start), "boardId": board == "all" ? .null : .string(board)], on: !start.isEmpty, retry: retry)
    }

    private var controls: some View {
        TeamFlex {
            HStack(spacing: 8) {
                TKIconButton("chevron-left", label: "Previous week", variant: .secondary, size: .sm) { move(-1) }
                TKButton("This week", variant: .secondary, size: .sm) { start = thisWeek; pick = nil }.disabled(start == thisWeek)
                TKIconButton("chevron-right", label: "Next week", variant: .secondary, size: .sm) { move(1) }
                if !start.isEmpty { Text("\(T.fmtShort(start)) – \(T.fmtShort(T.addDays(start, 6)))").tkLine(.label).foregroundStyle(TK.textPrimary).padding(.leading, 4) }
            }
            .fixedSize()
            TeamSelect(options: [.init(id: "all", label: "All boards")] + boards.map { .init(id: $0.id, label: $0.string("name"), board: $0) }, value: board, label: "Board") { board = $0; pick = nil }
                .teamFlex(basis: 170, grow: 1, maxWidth: 280, trailing: true)
        }
        .padding(.bottom, 20)
    }

    private func move(_ weeks: Int) { start = T.addDays(start, weeks * 7); pick = nil }
    private func name(_ id: String) -> String { engine.state.users[id]?.string("name") ?? "Former member" }
    private func csv(_ what: String) -> String { "\(what) \(board == "all" ? "All boards" : engine.state.boards[board]?.string("name") ?? "Board") week of \(start)" }

    private func openTask(_ id: String) {
        if engine.state.tasks[id] != nil { router.go(.task(id)) } else {
            toasts.push(Toast(title: "That task isn’t loaded here", description: "It may be finished and archived. Find it by its key in search."))
        }
    }

    // MARK: hours

    private func hours(_ d: TimesheetData, _ zone: String) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ReportCardHead("Timesheet", text: "Hours logged each day, in the workspace’s time zone (\(zone)). Click a number to see the entries behind it.") {
                FlowRow(spacing: 8) {
                    ReportCSVButton("Download CSV", name: csv("Timesheet")) { d.rows(name) }
                    ReportCSVButton("Entries CSV", name: csv("Time entries"), variant: .subtle) { d.entryRows(name) }.disabled(d.entries.isEmpty)
                }
            }
            TeamFlex(spacing: 24, alignment: .top) {
                ReportStat("Logged this week", TimesheetData.duration(d.total))
                ReportStat("Billable", TimesheetData.duration(d.billable) + (d.total > 0 ? " · \(TeamMath.round(d.billable / d.total * 100))%" : ""))
                ReportStat("Tasks with time", "\(d.tasks.count)")
            }
            .padding(.bottom, 16)
            if d.people.isEmpty {
                Text("No time logged this week. Start a timer or use Log time on a task.").tkLine(.bodySm).foregroundStyle(TK.textTertiary)
                    .multilineTextAlignment(.center).padding(.vertical, 28).frame(maxWidth: .infinity)
            } else {
                TimesheetGrid(minimum: 720) { grid(d) }
            }
            if let pick { entries(d, pick).padding(.top, 20) }
        }
        .teamCard(24)
    }

    private func grid(_ d: TimesheetData) -> some View {
        Grid(alignment: .trailing, horizontalSpacing: 0, verticalSpacing: 0) {
            let names = TimesheetText.width(["Total"] + d.people.map { name($0.userId) }, most: 200)
            GridRow {
                TimesheetHead("Person", leading: true, width: names)
                ForEach(Array(d.days.enumerated()), id: \.offset) { i, day in TimesheetHead("\(Self.weekdays[i]) \(Int(day.suffix(2)) ?? 0)") }
                TimesheetHead("Total"); TimesheetHead("Billable")
            }
            ForEach(d.people) { p in
                GridRow {
                    TimesheetText(name(p.userId), leading: true, width: names)
                    ForEach(0..<7, id: \.self) { i in
                        cell(p.minutes[i], d.billable(p.userId, d.days[i]), Pick(userId: p.userId, day: d.days[i]), "\(name(p.userId)), \(Self.weekdays[i])")
                    }
                    cell(p.total, p.billable, Pick(userId: p.userId), "\(name(p.userId)), week", strong: true)
                    TimesheetText(p.billable > 0 ? TeamMath.tenth(p.billable / 60) : "–", ink: p.billable > 0 ? TK.textSecondary : TK.textTertiary)
                }
            }
            GridRow {
                TimesheetText("Total", type: .label, leading: true, line: false, width: names)
                ForEach(0..<7, id: \.self) { i in cell(d.dayTotals[i], 0, Pick(day: d.days[i]), "Everyone, \(Self.weekdays[i])", strong: true) }
                cell(d.total, d.billable, Pick(), "Everyone, week", strong: true)
                TimesheetText(d.billable > 0 ? TeamMath.tenth(d.billable / 60) : "–", type: TKType.bodySm.with(weight: .medium), ink: d.billable > 0 ? TK.textPrimary : TK.textTertiary)
            }
        }
    }

    /// Minutes as hours, underlined when there are entries behind it.
    @ViewBuilder private func cell(_ minutes: Double, _ billable: Double, _ p: Pick, _ label: String, strong: Bool = false) -> some View {
        if minutes > 0 {
            let on = pick == p
            Button { pick = on ? nil : p } label: {
                TimesheetText(TeamMath.tenth(minutes / 60), type: TKType.bodySm.with(weight: strong ? .medium : .regular), underline: true)
                    .background(on ? TK.surfaceMuted : .clear).contentShape(.rect)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("\(label): \(TimesheetData.duration(minutes))" + (billable > 0 ? ", \(TimesheetData.duration(billable)) billable" : "")))
            .accessibilityAddTraits(on ? .isSelected : [])
        } else {
            TimesheetText("–", ink: TK.textTertiary).accessibilityLabel(Text("\(label): nothing"))
        }
    }

    private func entries(_ d: TimesheetData, _ p: Pick) -> some View {
        let shown = d.entries.filter { (p.userId == nil || $0.userId == p.userId) && (p.day == nil || $0.day == p.day) }
        let info = Dictionary(d.tasks.map { ($0.id, $0) }, uniquingKeysWith: { a, _ in a })
        let title = (p.userId.map(name) ?? "Everyone") + ", " + (p.day.map { T.fmtLong($0) } ?? "the whole week")
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("\(title) · \(TimesheetData.duration(shown.reduce(0) { $0 + $1.minutes }))").tkLine(.label).foregroundStyle(TK.textPrimary).frame(maxWidth: .infinity, alignment: .leading)
                TKIconButton("x", label: "Close the entries", size: .sm) { pick = nil }
            }
            .padding(.bottom, 8)
            if shown.isEmpty { Text("No entries.").tkLine(.bodySm).foregroundStyle(TK.textTertiary) }
            ForEach(shown) { e in
                let t = info[e.taskId]
                let meta = [p.userId == nil ? name(e.userId) : "", p.day == nil ? T.fmtShort(e.day) : "", e.billable ? "Billable" : ""].filter { !$0.isEmpty }.joined(separator: " · ")
                Button { openTask(e.taskId) } label: {
                    HStack(spacing: 12) {
                        Text(TimesheetData.duration(e.minutes)).tkLine(.control(13)).monospacedDigit().foregroundStyle(TK.textPrimary).frame(minWidth: 56, alignment: .leading)
                        HStack(spacing: 8) {
                            TeamMeta(t?.key ?? "").fixedSize()
                            Text(t?.title ?? "Task").tkLine(.bodySm).foregroundStyle(TK.textPrimary)
                        }
                        .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        if !meta.isEmpty { TeamMeta(meta).lineLimit(1).fixedSize() }
                    }
                    .frame(minHeight: 36).contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(16).background(TK.surfaceSubtle, in: .rect(cornerRadius: 6)).overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(TK.borderSubtle, lineWidth: 1))
    }

    // MARK: estimates

    private func estimates(_ d: TimesheetData) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            ReportCardHead("Estimate against actual", text: "Tasks with time this week: logged this week, logged in all, and the estimate.") { EmptyView() }
            if d.tasks.isEmpty {
                Text("No tasks have time this week.").tkLine(.bodySm).foregroundStyle(TK.textTertiary).padding(.vertical, 20).frame(maxWidth: .infinity)
            } else {
                let titles = TimesheetText.width(d.tasks.map { $0.key + "  " + $0.title }, most: 320)
                TimesheetGrid(minimum: max(560, titles + 4 * 84)) {
                    Grid(alignment: .trailing, horizontalSpacing: 0, verticalSpacing: 0) {
                        GridRow {
                            TimesheetHead("Task", leading: true, width: titles)
                            TimesheetHead("This week"); TimesheetHead("Logged in all").frame(minWidth: 92); TimesheetHead("Estimate"); TimesheetHead("Used")
                        }
                        ForEach(d.tasks) { t in
                            let used = t.estimate.map { TeamMath.round(t.logged / $0 * 100) }
                            GridRow {
                                Button { openTask(t.id) } label: { TimesheetText(t.title, key: t.key, leading: true, width: titles).contentShape(.rect) }.buttonStyle(.plain)
                                TimesheetText(TimesheetData.duration(t.week))
                                TimesheetText(TimesheetData.duration(t.logged))
                                TimesheetText(t.estimate.map(TimesheetData.duration) ?? "–", ink: t.estimate == nil ? TK.textTertiary : TK.textPrimary)
                                TimesheetText(used.map { "\($0)%" } ?? "–", ink: used == nil ? TK.textTertiary : (used ?? 0) > 100 ? TK.textDanger : TK.textSecondary)
                                    .accessibilityHint(Text((used ?? 0) > 100 ? "Over the estimate by \(TimesheetData.duration(t.logged - (t.estimate ?? 0)))" : ""))
                            }
                        }
                    }
                }
            }
        }
        .teamCard(24)
    }
}

/// A table that scrolls sideways under its minimum width and fills the card above it.
private struct TimesheetGrid<Content: View>: View {
    let minimum: CGFloat
    @ViewBuilder let content: Content
    @State private var width: CGFloat = 0
    @ScaledMetric private var scale: CGFloat = 1

    var body: some View {
        ScrollView(.horizontal) { content.frame(width: max(minimum * scale, width), alignment: .leading) }
            .scrollIndicators(.hidden).scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { width = $0 }
    }
}

private struct TimesheetHead: View {
    let text: String
    var leading = false
    var width: CGFloat?
    @ScaledMetric private var scale: CGFloat = 1
    init(_ text: String, leading: Bool = false, width: CGFloat? = nil) { self.text = text; self.leading = leading; self.width = width }
    var body: some View {
        Text(text).tkLine(.labelSm).foregroundStyle(TK.textTertiary).lineLimit(1)
            .padding(.trailing, 8).padding(.leading, leading ? 0 : 8)
            .frame(width: width.map { $0 * scale }, alignment: .leading)
            .frame(maxWidth: width == nil ? .infinity : nil, minHeight: 36, alignment: leading ? .leading : .trailing)
            .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
            .accessibilityAddTraits(.isHeader)
    }
}

private struct TimesheetText: View {
    let text: String
    var type: TKType = .bodySm
    var ink: Color = TK.textPrimary
    var key: String?
    var leading = false, line = true, underline = false
    var width: CGFloat?
    @ScaledMetric private var scale: CGFloat = 1

    /// A first column wide enough for its longest text (a table's automatic layout), up to a limit.
    static func width(_ texts: [String], most: CGFloat) -> CGFloat {
        guard let font = UIFont(name: TKType.bodySm.weight.postScript, size: TKType.bodySm.size) else { return most }
        let longest = texts.map { ($0 as NSString).size(withAttributes: [.font: font]).width }.max() ?? 0
        return min(most, max(116, longest + 24))
    }

    init(_ text: String, type: TKType = .bodySm, ink: Color = TK.textPrimary, key: String? = nil, leading: Bool = false, line: Bool = true, underline: Bool = false, width: CGFloat? = nil) {
        self.text = text; self.type = type; self.ink = ink; self.key = key; self.leading = leading; self.line = line; self.underline = underline; self.width = width
    }

    var body: some View {
        HStack(spacing: 8) {
            if let key { TeamMeta(key).fixedSize() }
            Text(text).tkLine(type).monospacedDigit().foregroundStyle(ink)
                .overlay(alignment: .bottom) { if underline { Rectangle().fill(TK.borderDefault).frame(height: 1).offset(y: 2) } }
        }
        .lineLimit(1)
        .padding(.trailing, 8).padding(.leading, leading ? 0 : 8)
        .frame(width: width.map { $0 * scale }, alignment: .leading)
        .frame(maxWidth: width == nil ? .infinity : nil, minHeight: 40, alignment: leading ? .leading : .trailing)
        .overlay(alignment: .bottom) { if line { Rectangle().fill(TK.borderSubtle).frame(height: 1) } }
    }
}
