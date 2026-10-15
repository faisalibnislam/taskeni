import SwiftUI
import TaskeniKit
import WidgetKit

// "Due today" widgets. Data: a live fetch with the shared Keychain token when the App Group /
// access group is configured (paid account), else the snapshot the app saved, else a placeholder.

struct DueEntry: TimelineEntry {
    var date: Date
    var snapshot: WidgetSnapshot?
    var linked: Bool

    static let placeholder = DueEntry(date: Date(), snapshot: WidgetSnapshot(
        today: QuickAdd.today(),
        tasks: [
            TaskSummary(id: "1", key: "TSK-12", title: "Write launch brief", board: "Marketing", boardId: "b", dueDate: QuickAdd.today()),
            TaskSummary(id: "2", key: "TSK-15", title: "Review pricing page", board: "Web", boardId: "b", dueDate: QuickAdd.today()),
            TaskSummary(id: "3", key: "TSK-9", title: "Send invoices", board: "Ops", boardId: "b", dueDate: "2000-01-01"),
        ],
        appURL: ServerConfig.production.appURL), linked: true)
}

struct DueProvider: TimelineProvider {
    func placeholder(in context: Context) -> DueEntry { .placeholder }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (DueEntry) -> Void) {
        if context.isPreview { completion(.placeholder); return }
        Task { completion(await Self.load()) }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<DueEntry>) -> Void) {
        Task {
            let entry = await Self.load()
            // Refresh every 30 minutes and just after midnight.
            let next = min(Date().addingTimeInterval(30 * 60), Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400)).addingTimeInterval(60))
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }

    static func load() async -> DueEntry {
        let session = TaskeniSession()
        if let api = session.api(), let r = try? await api.myTasks(due: .today) {
            let snap = WidgetSnapshot(today: r.today ?? QuickAdd.today(), tasks: r.tasks, appURL: session.server.appURL)
            SharedStore.saveSnapshot(snap)
            return DueEntry(date: Date(), snapshot: snap, linked: true)
        }
        let snap = SharedStore.loadSnapshot()
        return DueEntry(date: Date(), snapshot: snap, linked: snap != nil || session.isLinked)
    }
}

private func taskLink(_ t: TaskSummary) -> URL { DeepLink.openPath("/b/\(t.boardId)/t/\(t.id)").url }
private let homeLink = DeepLink.openPath("/home").url

struct DueTodayView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DueEntry

    var body: some View {
        if let snap = entry.snapshot {
            switch family {
            case .systemSmall: small(snap)
            case .systemLarge: list(snap, limit: 8)
            default: list(snap, limit: 4)
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                Image("Mark").resizable().frame(width: 24, height: 24).clipShape(RoundedRectangle(cornerRadius: 6)).accessibilityHidden(true)
                Text("Sign in to Taskeni to see what's due.").font(.caption).foregroundStyle(Theme.ink2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(homeLink)
        }
    }

    private func header(_ snap: WidgetSnapshot) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("\(snap.open.count)")
                .font(.system(size: 30, weight: .light))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
            Text(snap.open.count == 1 ? "due" : "due")
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.ink2)
            if snap.overdueCount > 0 {
                Text("· \(snap.overdueCount) overdue")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.danger)
            }
            Spacer(minLength: 0)
            Image("Mark").resizable().frame(width: 18, height: 18).clipShape(RoundedRectangle(cornerRadius: 5)).accessibilityHidden(true)
        }
    }

    private func small(_ snap: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                Text("\(snap.open.count)")
                    .font(.system(size: 40, weight: .light))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                Spacer()
                Image("Mark").resizable().frame(width: 18, height: 18).clipShape(RoundedRectangle(cornerRadius: 5)).accessibilityHidden(true)
            }
            Text(snap.overdueCount > 0 ? "\(snap.overdueCount) overdue" : "due today")
                .font(.caption.weight(.semibold))
                .foregroundStyle(snap.overdueCount > 0 ? Theme.danger : Theme.ink2)
            Spacer(minLength: 0)
            if let first = snap.open.first {
                Text(first.title)
                    .font(.footnote.weight(.medium))
                    .foregroundStyle(Theme.ink)
                    .lineLimit(2)
            } else {
                Text("All clear").font(.footnote.weight(.medium)).foregroundStyle(Theme.success)
            }
        }
        .widgetURL(snap.open.first.map(taskLink) ?? homeLink)
        .accessibilityElement(children: .combine)
    }

    private func list(_ snap: WidgetSnapshot, limit: Int) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            header(snap)
            if snap.open.isEmpty {
                Spacer(minLength: 0)
                Label("Nothing due today", systemImage: "checkmark.circle")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(Theme.success)
                Spacer(minLength: 0)
            } else {
                ForEach(snap.open.prefix(limit)) { task in
                    HStack(spacing: 8) {
                        Button(intent: WidgetCompleteTaskIntent(key: task.key)) {
                            Image(systemName: "circle")
                                .font(.body)
                                .foregroundStyle(Theme.ink3)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Mark \(task.title) done")
                        Link(destination: taskLink(task)) {
                            HStack(spacing: 6) {
                                Text(task.title)
                                    .font(.footnote)
                                    .foregroundStyle(Theme.ink)
                                    .lineLimit(1)
                                Spacer(minLength: 4)
                                if (task.dueDate ?? snap.today) < snap.today {
                                    Text("Late").font(.caption2.weight(.semibold)).foregroundStyle(Theme.danger)
                                } else if let t = task.dueTime {
                                    Text(t).font(.caption2.monospacedDigit()).foregroundStyle(Theme.ink3)
                                }
                            }
                        }
                    }
                }
                if snap.open.count > limit {
                    Text("+\(snap.open.count - limit) more").font(.caption2).foregroundStyle(Theme.ink3)
                }
                Spacer(minLength: 0)
            }
        }
        .widgetURL(homeLink)
    }
}

struct DueTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DueToday", provider: DueProvider()) { entry in
            DueTodayView(entry: entry)
                .containerBackground(Theme.background, for: .widget)
        }
        .configurationDisplayName("Due Today")
        .description("Your tasks due today and overdue. Tick them off right here.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

/// Lock Screen: overdue / due counts.
struct DueCountsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DueCounts", provider: DueProvider()) { entry in
            DueCountsView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Due & Overdue")
        .description("How many Taskeni tasks are due today and overdue.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct DueCountsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DueEntry

    var body: some View {
        let due = entry.snapshot?.dueTodayCount ?? 0
        let overdue = entry.snapshot?.overdueCount ?? 0
        Group {
            switch family {
            case .accessoryCircular:
                ZStack {
                    AccessoryWidgetBackground()
                    VStack(spacing: 0) {
                        Text("\(due + overdue)").font(.title2.bold()).monospacedDigit()
                        Text(overdue > 0 ? "\(overdue) late" : "due").font(.system(size: 9))
                    }
                }
            case .accessoryInline:
                Label("\(due) due · \(overdue) overdue", systemImage: "checklist")
            default:
                VStack(alignment: .leading, spacing: 1) {
                    Label("Taskeni", systemImage: "checklist").font(.caption.bold())
                    Text("\(due) due today").font(.caption)
                    Text("\(overdue) overdue").font(.caption).foregroundStyle(overdue > 0 ? .primary : .secondary)
                }
            }
        }
        .widgetURL(homeLink)
        .accessibilityLabel("\(due) tasks due today, \(overdue) overdue")
    }
}
