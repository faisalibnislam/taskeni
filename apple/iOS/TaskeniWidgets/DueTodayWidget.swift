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

struct DueTodayView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DueEntry

    var body: some View {
        if let snap = entry.snapshot {
            switch family {
            case .systemSmall: small(snap)
            default: medium(snap)
            }
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Image("Mark").resizable().frame(width: 20, height: 20).accessibilityHidden(true)
                Text("Open Taskeni to link your account").font(.caption)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        }
    }

    private func small(_ snap: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text("\(snap.open.count)").font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                Spacer()
                Image("Mark").resizable().frame(width: 16, height: 16).accessibilityHidden(true)
            }
            Text(snap.open.count == 1 ? "task due" : "tasks due").font(.caption).foregroundStyle(.secondary)
            if snap.overdueCount > 0 {
                Text("\(snap.overdueCount) overdue").font(.caption2.weight(.semibold)).foregroundStyle(.red)
            }
            Spacer(minLength: 0)
            if let first = snap.open.first {
                Text(first.title).font(.caption.weight(.medium)).lineLimit(2)
            }
        }
        .widgetURL(snap.open.first.map(taskLink) ?? DeepLink.openPath("/my").url)
        .accessibilityElement(children: .combine)
    }

    private func medium(_ snap: WidgetSnapshot) -> some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text("\(snap.open.count)").font(.system(size: 34, weight: .bold, design: .rounded)).monospacedDigit()
                Text("due today").font(.caption).foregroundStyle(.secondary)
                if snap.overdueCount > 0 {
                    Text("\(snap.overdueCount) overdue").font(.caption2.weight(.semibold)).foregroundStyle(.red)
                }
                Spacer()
                Image("Mark").resizable().frame(width: 16, height: 16).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 6) {
                if snap.open.isEmpty {
                    Text("Nothing due today 🎉").font(.subheadline)
                }
                ForEach(snap.open.prefix(4)) { task in
                    Link(destination: taskLink(task)) {
                        HStack(spacing: 6) {
                            Circle()
                                .fill((task.dueDate ?? snap.today) < snap.today ? Color.red : Color.primary.opacity(0.35))
                                .frame(width: 6, height: 6)
                            Text(task.title).font(.caption).lineLimit(1)
                            Spacer(minLength: 0)
                            Text(task.key).font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .widgetURL(DeepLink.openPath("/my").url)
    }
}

struct DueTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DueToday", provider: DueProvider()) { entry in
            DueTodayView(entry: entry)
                .containerBackground(Color("WidgetBackground"), for: .widget)
        }
        .configurationDisplayName("Due Today")
        .description("Your Taskeni tasks due today and overdue.")
        .supportedFamilies([.systemSmall, .systemMedium])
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
        .widgetURL(DeepLink.openPath("/my").url)
        .accessibilityLabel("\(due) tasks due today, \(overdue) overdue")
    }
}
