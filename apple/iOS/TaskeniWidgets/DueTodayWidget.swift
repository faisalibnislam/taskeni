import SwiftUI
import TaskeniKit
import WidgetKit

// "Due today" widgets. Data: the snapshot the app saved when it is under 10 minutes old (and for
// today), else a live fetch with the shared Keychain token when the App Group / access group is
// configured (paid account), else the older snapshot, else a placeholder.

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
            let (entry, fromFreshSnapshot) = await Self.loadWithSource()
            // A snapshot the app just saved is good for an hour (the app reloads the widgets when
            // it changes); otherwise check again in 30 minutes. Always refresh just after midnight.
            let interval: TimeInterval = fromFreshSnapshot ? 60 * 60 : 30 * 60
            let midnight = Calendar.current.startOfDay(for: Date().addingTimeInterval(86_400)).addingTimeInterval(60)
            let next = min(Date().addingTimeInterval(interval), midnight)
            completion(Timeline(entries: [entry], policy: .after(next)))
        }
    }

    /// How long the app's saved snapshot counts as fresh enough to skip the network.
    static let snapshotFreshness: TimeInterval = 10 * 60

    static func load() async -> DueEntry { await loadWithSource().entry }

    /// The entry, and whether it came from a fresh shared snapshot (no network call).
    static func loadWithSource() async -> (entry: DueEntry, fromFreshSnapshot: Bool) {
        let saved = SharedStore.loadSnapshot()
        if let saved, saved.today == QuickAdd.today(),
           Date().timeIntervalSince(saved.updatedAt) < snapshotFreshness {
            return (DueEntry(date: Date(), snapshot: saved, linked: true), true)
        }
        let session = TaskeniSession()
        if let api = session.api(), let r = try? await api.myTasks(due: .today) {
            let snap = WidgetSnapshot(today: r.today ?? QuickAdd.today(), tasks: r.tasks, appURL: session.server.appURL)
            SharedStore.saveSnapshot(snap)
            return (DueEntry(date: Date(), snapshot: snap, linked: true), false)
        }
        return (DueEntry(date: Date(), snapshot: saved, linked: saved != nil || session.isLinked), false)
    }
}

private func taskLink(_ t: TaskSummary) -> URL { DeepLink.openPath("/b/\(t.boardId)/t/\(t.id)").url }
private let homeLink = DeepLink.openPath("/home").url

/// The Taskeni mark (a template glyph). Desaturated in the accented (tinted/clear) rendering mode.
private func mark(_ size: CGFloat) -> some View {
    Image("Mark")
        .resizable()
        .widgetAccentedRenderingMode(.accentedDesaturated)
        .frame(width: size, height: size)
        .accessibilityHidden(true)
}

struct DueTodayView: View {
    @Environment(\.widgetFamily) private var family
    let entry: DueEntry

    var body: some View {
        if let snap = entry.snapshot {
            switch family {
            case .systemSmall: small(snap)
            // Show as many rows as fit (device size, Dynamic Type), most first.
            case .systemLarge:
                ViewThatFits(in: .vertical) {
                    ForEach([8, 7, 6, 5, 4, 3], id: \.self) { list(snap, limit: $0) }
                }
            default:
                ViewThatFits(in: .vertical) {
                    ForEach([4, 3, 2, 1], id: \.self) { list(snap, limit: $0) }
                }
            }
        } else {
            VStack(alignment: .leading, spacing: 8) {
                mark(24)
                Text("Sign in to Taskeni to see what's due.").font(.caption).foregroundStyle(Theme.ink2)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(homeLink)
        }
    }

    private func header(_ snap: WidgetSnapshot) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Text("\(snap.open.count)")
                .font(.system(size: 30, weight: .medium))
                .monospacedDigit()
                .foregroundStyle(Theme.ink)
                .widgetAccentable()
            Text("due")
                .font(.caption.weight(.medium))
                .foregroundStyle(Theme.ink2)
            if snap.overdueCount > 0 {
                Text("· \(snap.overdueCount) overdue")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.danger)
                    .widgetAccentable()
            }
            Spacer(minLength: 0)
            mark(18)
        }
    }

    private func small(_ snap: WidgetSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .top) {
                Text("\(snap.open.count)")
                    .font(.system(size: 40, weight: .medium))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .widgetAccentable()
                Spacer()
                mark(18)
            }
            Text(snap.overdueCount > 0 ? "\(snap.overdueCount) overdue" : "due today")
                .font(.caption.weight(.semibold))
                .foregroundStyle(snap.overdueCount > 0 ? Theme.danger : Theme.ink2)
                .widgetAccentable(snap.overdueCount > 0)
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
                                // 32pt hit area; the row stays 24pt tall (4pt reaches into the
                                // 8pt gap above and below, so neighbouring circles don't overlap).
                                .frame(width: 32, height: 32)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .padding(.vertical, -4)
                        .padding(.horizontal, -6)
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
        .configurationDisplayName("Due today")
        .description("See your tasks due today and overdue, and tick them off right here.")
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
        .configurationDisplayName("Due & overdue")
        .description("See how many Taskeni tasks are due today and overdue.")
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
                    // Count + a short caption (11pt+); at large text sizes, count + a symbol.
                    ViewThatFits {
                        VStack(spacing: 0) {
                            Text("\(due + overdue)").font(.title2.bold()).monospacedDigit().widgetAccentable()
                            Text(overdue > 0 ? "\(overdue) late" : "due").font(.caption2).lineLimit(1)
                        }
                        VStack(spacing: 0) {
                            Text("\(due + overdue)").font(.title3.bold()).monospacedDigit().widgetAccentable()
                            Image(systemName: overdue > 0 ? "exclamationmark.circle" : "checklist").font(.caption2)
                        }
                    }
                    .padding(4)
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
