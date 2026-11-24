import SwiftUI
import TaskeniKit

/// Timesheet (Pro and Business): hours logged per person per day for one week, Monday to Sunday
/// in the workspace's time zone, with totals and the billable share. Click a number to see the
/// entries behind it. Below, each task's estimate against what was logged. Week, board and CSV
/// export are in the toolbar; the divider between the two tables drags.
struct TimesheetView: View {
    @State private var store = TimesheetStore()

    var body: some View {
        content
            .navigationTitle("Timesheet")
            .navigationSubtitle("\(AClock.short(store.start)) – \(AClock.short(store.end)) · \(store.scopeName)")
            .toolbar { toolbar }
            .task { await store.load() }
            .workspaceActions(WorkspaceActions(
                refresh: { Task { await store.load() } },
                exportCSV: store.sheet == nil ? [] : [(title: String(localized: "Timesheet…"), run: { export(entries: false) }),
                                                      (title: String(localized: "Time Entries…"), run: { export(entries: true) })],
                previousWeek: { store.move(-1) },
                nextWeek: { store.move(1) },
                thisWeek: store.start == store.thisWeek ? nil : { store.start = store.thisWeek },
                board: store.notInPlan ? nil : WorkspaceFilter(any: String(localized: "All Boards"), AppState.shared.boards.map { (id: $0.id, title: $0.name) },
                                                               selection: $store.boardId)))
    }

    @ViewBuilder private var content: some View {
        if store.notInPlan {
            EmptyState(String(localized: "Timesheets Are Part of Pro and Business"), icon: "clock",
                       message: String(localized: "Hours logged per person and day, with the billable share and estimates against actuals."))
        } else if let sheet = store.sheet {
            TimesheetContent(sheet: sheet, store: store)
        } else if let error = store.error {
            EmptyState(String(localized: "Couldn't Load the Timesheet"), icon: "cloud-off", message: error) {
                Button("Try Again") { Task { await store.load() } }
            }
        } else if store.loaded {
            EmptyState(String(localized: "No Timesheet Yet"), icon: "clock",
                       message: String(localized: "Time logged on tasks shows here, per person and day. Start a timer or use Log time on a task."))
        } else {
            ProgressView("Adding up the hours…").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    @ToolbarContentBuilder private var toolbar: some ToolbarContent {
        ToolbarItemGroup(placement: .automatic) {
            ControlGroup {
                Button { store.move(-1) } label: { Label("Previous Week", lucide: "chevron-left") }
                    .help("Previous week (⌥⌘[)")
                    .accessibilityIdentifier("timesheet.previous")
                Button { store.move(1) } label: { Label("Next Week", lucide: "chevron-right") }
                    .help("Next week (⌥⌘])")
                    .accessibilityIdentifier("timesheet.next")
            }
            Button("This Week") { store.start = store.thisWeek }
                .disabled(store.start == store.thisWeek)
                .help("Go to this week")
                .accessibilityIdentifier("timesheet.thisWeek")
            Picker(selection: $store.boardId) {
                Text("All Boards").tag(String?.none)
                Divider()
                ForEach(AppState.shared.boards) { Text($0.name).tag(Optional($0.id)) }
            } label: { Label("Board", lucide: "columns-3") }
            .pickerStyle(.menu)
            .fixedSize()
            .help("Board")
            .accessibilityIdentifier("timesheet.board")
            Menu {
                Button("Timesheet CSV…") { export(entries: false) }
                Button("Time Entries CSV…") { export(entries: true) }
                    .disabled(store.sheet?.entries.isEmpty ?? true)
            } label: {
                Label("Export", lucide: "download")
            }
            .disabled(store.sheet == nil)
            .help("Save the timesheet or its entries as CSV")
            .accessibilityIdentifier("timesheet.export")
        }
    }

    private func export(entries: Bool) {
        guard let sheet = store.sheet else { return }
        let what = entries ? "Time entries" : "Timesheet"
        TeamPagesCSV.save(name: "\(what) \(store.scopeName) week of \(store.start)",
                          rows: entries ? sheet.entryCsvRows(name: TimesheetStore.name) : sheet.csvRows(name: TimesheetStore.name))
    }
}

/// A cell the user picked: one person (or everyone) on one day (or the whole week).
struct TimesheetPick: Hashable {
    var userId: String?
    var day: String?
}

private struct TimesheetContent: View {
    let sheet: Timesheet
    let store: TimesheetStore

    var body: some View {
        VStack(spacing: 0) {
            stats
            VSplitView {
                TimesheetHoursTable(sheet: sheet)
                    .frame(minHeight: 180, idealHeight: CGFloat(sheet.people.count + 1) * 30 + 90)
                TimesheetEstimatesTable(sheet: sheet)
                    .frame(minHeight: 160)
            }
        }
        .background(Palette.background)
    }

    private var stats: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 32) {
                stat(String(localized: "Logged this week"), TeamFormat.duration(sheet.total))
                stat(String(localized: "Billable"), TeamFormat.duration(sheet.billable) + (sheet.billableShare.map { " · \($0)%" } ?? ""))
                stat(String(localized: "Tasks with time"), "\(sheet.tasks.count)")
                Spacer()
            }
            Text("Hours logged each day, in the workspace's time zone (\(TimesheetStore.zone.identifier)). Click a number to see the entries behind it. Each entry counts on the day it was logged; mark entries billable in a task's Time section. Private boards you aren't on are never counted.")
                .font(.subheadline).foregroundStyle(Palette.secondary)
            if sheet.truncated {
                Label(String(localized: "This workspace has more tasks than one timesheet reads, so some time may be missing. Filter by board for exact numbers."), lucide: "triangle-alert")
                    .font(.subheadline).foregroundStyle(Palette.warning)
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 14)
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func stat(_ label: String, _ value: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label).font(.subheadline).foregroundStyle(Palette.secondary)
            Text(value).font(.bigNumber(.title2)).monospacedDigit().foregroundStyle(Palette.ink)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Hours

/// A person's week (or the totals) as a table row.
private struct HoursRow: Identifiable {
    let id: String
    let name: String
    let color: String?
    let avatar: String?
    let isTotal: Bool
    let minutes: [Double]
    let total: Double
    let billable: Double
    var d0: Double { minutes[0] }
    var d1: Double { minutes[1] }
    var d2: Double { minutes[2] }
    var d3: Double { minutes[3] }
    var d4: Double { minutes[4] }
    var d5: Double { minutes[5] }
    var d6: Double { minutes[6] }
}

private struct TimesheetHoursTable: View {
    let sheet: Timesheet
    @State private var sort: [KeyPathComparator<HoursRow>] = [KeyPathComparator(\.total, order: .reverse)]
    @State private var selection: Set<String> = []
    @State private var pick: TimesheetPick?

    private static let weekdays = [String(localized: "Mon"), String(localized: "Tue"), String(localized: "Wed"), String(localized: "Thu"),
                                   String(localized: "Fri"), String(localized: "Sat"), String(localized: "Sun")]

    var body: some View {
        let people = sheet.people.map { p in
            let u = AccountStore.shared.users[p.userId]
            return HoursRow(id: p.userId, name: TimesheetStore.name(p.userId), color: u?.color, avatar: u?.avatar, isTotal: false,
                            minutes: p.minutes.count == 7 ? p.minutes : Array(repeating: 0, count: 7), total: p.total, billable: p.billable)
        }
        .sorted(using: sort)
        let totals = HoursRow(id: "_total", name: String(localized: "Total"), color: nil, avatar: nil, isTotal: true,
                              minutes: sheet.dayTotals.count == 7 ? sheet.dayTotals : Array(repeating: 0, count: 7), total: sheet.total, billable: sheet.billable)
        let rows = people + [totals]
        VStack(alignment: .leading, spacing: 8) {
            Text("Hours per Person").font(.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
            if people.isEmpty {
                TeamEmptyLine(String(localized: "No time logged this week. Start a timer or use Log time on a task."))
                Spacer()
            } else {
                Table(rows, selection: $selection, sortOrder: $sort) {
                    TableColumn("Person", value: \.name) { r in
                        if r.isTotal {
                            Text("Total").fontWeight(.medium)
                        } else {
                            HStack(spacing: 8) {
                                Avatar(name: r.name, color: r.color, image: r.avatar, size: 20)
                                Text(r.name)
                            }
                        }
                    }
                    .width(min: 150, ideal: 190)
                    TableColumn(header(0), value: \.d0) { r in cell(r, 0) }.width(min: 52, ideal: 64)
                    TableColumn(header(1), value: \.d1) { r in cell(r, 1) }.width(min: 52, ideal: 64)
                    TableColumn(header(2), value: \.d2) { r in cell(r, 2) }.width(min: 52, ideal: 64)
                    TableColumn(header(3), value: \.d3) { r in cell(r, 3) }.width(min: 52, ideal: 64)
                    TableColumn(header(4), value: \.d4) { r in cell(r, 4) }.width(min: 52, ideal: 64)
                    TableColumn(header(5), value: \.d5) { r in cell(r, 5) }.width(min: 52, ideal: 64)
                    TableColumn(header(6), value: \.d6) { r in cell(r, 6) }.width(min: 52, ideal: 64)
                    TableColumn("Total", value: \.total) { r in
                        TimesheetCell(sheet: sheet, minutes: r.total, billable: r.billable, strong: true,
                                      pick: TimesheetPick(userId: r.isTotal ? nil : r.id, day: nil), label: "\(r.name), " + String(localized: "week"), picked: $pick)
                    }
                    .width(min: 60, ideal: 72)
                    TableColumn("Billable", value: \.billable) { r in
                        Text(r.billable > 0 ? TeamFormat.hours(r.billable) : "–").monospacedDigit()
                            .fontWeight(r.isTotal ? .medium : .regular)
                            .foregroundStyle(r.billable > 0 ? Palette.secondary : Palette.tertiary)
                            .frame(maxWidth: .infinity, alignment: .trailing)
                    }
                    .width(min: 60, ideal: 72)
                }
                .contextMenu(forSelectionType: String.self) { ids in
                    if let id = ids.first {
                        Button("Show the Week's Entries") { pick = TimesheetPick(userId: id == "_total" ? nil : id, day: nil) }
                    }
                } primaryAction: { ids in
                    if let id = ids.first { pick = TimesheetPick(userId: id == "_total" ? nil : id, day: nil) }
                }
                .accessibilityIdentifier("timesheet.hours")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func header(_ i: Int) -> String {
        let day = sheet.days.indices.contains(i) ? sheet.days[i] : ""
        return "\(Self.weekdays[i]) \(Int(day.suffix(2)) ?? 0)"
    }

    private func cell(_ r: HoursRow, _ i: Int) -> some View {
        let day = sheet.days.indices.contains(i) ? sheet.days[i] : nil
        let bill = sheet.entries.filter { ($0.userId == r.id || r.isTotal) && $0.day == day && $0.billable }.reduce(0) { $0 + $1.minutes }
        return TimesheetCell(sheet: sheet, minutes: r.minutes[i], billable: bill, strong: r.isTotal,
                             pick: TimesheetPick(userId: r.isTotal ? nil : r.id, day: day), label: "\(r.name), \(Self.weekdays[i])", picked: $pick)
    }
}

/// A number of minutes as hours ("1.5"); empty cells show a quiet dash. Click for its entries.
private struct TimesheetCell: View {
    let sheet: Timesheet
    let minutes: Double
    var billable: Double = 0
    var strong = false
    let pick: TimesheetPick
    let label: String
    @Binding var picked: TimesheetPick?

    var body: some View {
        if minutes <= 0 {
            Text("–").foregroundStyle(Palette.tertiary).frame(maxWidth: .infinity, alignment: .trailing)
                .accessibilityLabel(String(localized: "\(label): nothing logged"))
        } else {
            let tip = TeamFormat.duration(minutes) + (billable > 0 ? String(localized: ", \(TeamFormat.duration(billable)) billable") : "")
            Button { picked = picked == pick ? nil : pick } label: {
                Text(TeamFormat.hours(minutes))
                    .monospacedDigit()
                    .fontWeight(strong ? .medium : .regular)
                    .foregroundStyle(Palette.ink)
                    .underline(true, color: Palette.separator)
                    .padding(.horizontal, 4)
                    .background(picked == pick ? Palette.raised : .clear, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(tip)
            .accessibilityLabel("\(label): \(tip)")
            .accessibilityHint("Shows the entries behind this number")
            .debugModal(delay: 2) { if $0 == "timesheet.entries", DebugModal.once($0) { picked = pick } }
            .popover(isPresented: Binding(get: { picked == pick }, set: { if !$0, picked == pick { picked = nil } }), arrowEdge: .bottom) {
                TimesheetEntriesPopover(sheet: sheet, pick: pick)
            }
        }
    }
}

/// The entries behind a number: time, task and who/when.
private struct TimesheetEntriesPopover: View {
    let sheet: Timesheet
    let pick: TimesheetPick
    @Environment(Router.self) private var router

    var body: some View {
        let shown = sheet.entries(userId: pick.userId, day: pick.day)
        let title = [pick.userId.map(TimesheetStore.name) ?? String(localized: "Everyone"),
                     pick.day.flatMap(DueText.date).map { $0.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: "UTC")!).weekday(.wide).month(.abbreviated).day()) } ?? String(localized: "the whole week")]
            .joined(separator: ", ")
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Text(title).font(.dialogHeading)
                Spacer()
                Text(TeamFormat.duration(shown.reduce(0) { $0 + $1.minutes })).font(.body.weight(.medium)).monospacedDigit().foregroundStyle(Palette.secondary)
            }
            if shown.isEmpty { TeamEmptyLine(String(localized: "No entries.")) }
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 0) {
                    ForEach(shown) { e in
                        let t = sheet.task(e.taskId)
                        Button { if let t { router.openTask(t.key) } } label: {
                            HStack(alignment: .firstTextBaseline, spacing: 10) {
                                Text(TeamFormat.duration(e.minutes)).fontWeight(.medium).monospacedDigit().frame(minWidth: 52, alignment: .leading)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(t?.title ?? String(localized: "Task")).font(.taskNameSmall).foregroundStyle(Palette.ink).lineLimit(2)
                                    Text([t?.key ?? "", pick.userId == nil ? TimesheetStore.name(e.userId) : "", pick.day == nil ? AClock.short(e.day) : "",
                                          e.billable ? String(localized: "Billable") : ""].filter { !$0.isEmpty }.joined(separator: " · "))
                                        .font(.subheadline).foregroundStyle(Palette.secondary)
                                }
                                Spacer(minLength: 0)
                            }
                            .padding(.vertical, 4)
                        }
                        .buttonStyle(.teamRow)
                        .disabled(t == nil)
                        .contextMenu { if let t { WorkspaceTaskMenu(key: t.key) } }
                        .accessibilityIdentifier("timesheet.entry.\(e.id)")
                    }
                }
            }
            .frame(maxHeight: 340)
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(14)
        .frame(width: 380)
    }
}

// MARK: - Estimate against actual

private struct EstimateRow: Identifiable {
    let task: Timesheet.TaskRow
    var id: String { task.id }
    var title: String { task.title }
    var week: Double { task.week }
    var logged: Double { task.logged }
    var estimate: Double { task.estimate ?? -1 }
    var used: Double { task.estimate.map { $0 > 0 ? task.logged / $0 : -1 } ?? -1 }
}

private struct TimesheetEstimatesTable: View {
    let sheet: Timesheet
    @State private var sort: [KeyPathComparator<EstimateRow>] = [KeyPathComparator(\.week, order: .reverse)]
    @State private var selection: Set<String> = []
    @Environment(Router.self) private var router

    var body: some View {
        let rows = sheet.tasks.map(EstimateRow.init).sorted(using: sort)
        VStack(alignment: .leading, spacing: 8) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Estimate Against Actual").font(.body.weight(.semibold)).accessibilityAddTraits(.isHeader)
                TeamCaption(String(localized: "Tasks with time this week: logged this week, logged in all, and the estimate. Select a task to see it in the task panel."))
            }
            if rows.isEmpty {
                TeamEmptyLine(String(localized: "No tasks have time this week."))
                Spacer()
            } else {
                Table(rows, selection: $selection, sortOrder: $sort) {
                    TableColumn("Task", value: \.title) { r in
                        HStack(spacing: 8) {
                            Text(r.task.key).font(.subheadline).foregroundStyle(Palette.tertiary).monospacedDigit()
                            Text(r.title).font(.taskNameSmall)
                        }
                    }
                    .width(min: 220, ideal: 340)
                    TableColumn("This Week", value: \.week) { r in num(TeamFormat.duration(r.week)) }
                        .width(min: 70, ideal: 90)
                    TableColumn("Logged in All", value: \.logged) { r in num(TeamFormat.duration(r.logged)) }
                        .width(min: 80, ideal: 100)
                    TableColumn("Estimate", value: \.estimate) { r in
                        num(r.task.estimate.map(TeamFormat.duration) ?? "–", tone: r.task.estimate == nil ? Palette.tertiary : Palette.ink)
                    }
                    .width(min: 70, ideal: 90)
                    TableColumn("Used", value: \.used) { r in
                        if r.used >= 0 {
                            let pct = Int((r.used * 100).rounded())
                            num("\(pct)%", tone: pct > 100 ? Palette.danger : Palette.secondary)
                                .help(pct > 100 ? String(localized: "Over the estimate by \(TeamFormat.duration(r.logged - r.estimate))") : "")
                        } else {
                            num("–", tone: Palette.tertiary)
                        }
                    }
                    .width(min: 56, ideal: 70)
                }
                .contextMenu(forSelectionType: String.self) { ids in
                    if let id = ids.first, let t = sheet.task(id) { WorkspaceTaskMenu(key: t.key) }
                } primaryAction: { ids in
                    if let id = ids.first, let t = sheet.task(id) { router.openTaskPage(t.key) }
                }
                .onChange(of: selection) { _, ids in
                    if ids.count == 1, let id = ids.first, let t = sheet.task(id) { router.openTask(t.key) }
                }
                .accessibilityIdentifier("timesheet.estimates")
            }
        }
        .padding(.horizontal, 20)
        .padding(.vertical, 12)
    }

    private func num(_ s: String, tone: Color = Palette.ink) -> some View {
        Text(s).monospacedDigit().foregroundStyle(tone).frame(maxWidth: .infinity, alignment: .trailing)
    }
}
