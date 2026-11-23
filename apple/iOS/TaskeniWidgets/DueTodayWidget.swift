import SwiftUI
import TaskeniKit
import WidgetKit

// "Due today" widgets (Home Screen, StandBy and Lock Screen). Data: the snapshot the app saved when
// it is under 10 minutes old (and for today), else a live fetch with the shared Keychain token when
// the App Group / access group is configured (paid account), else the older snapshot (shown as
// stale), else the signed-out state.

struct WidgetDueEntry: TimelineEntry {
    var date: Date
    var snapshot: WidgetSnapshot?
    var linked: Bool
    /// The snapshot is an older one the widget couldn't refresh.
    var stale = false

    static let placeholder = WidgetDueEntry(date: Date(), snapshot: WidgetSnapshot(
        today: QuickAdd.today(),
        tasks: [
            TaskSummary(id: "1", key: "TSK-12", title: String(localized: "Write the launch brief"), board: "Marketing", boardId: "b", dueDate: QuickAdd.today(), dueTime: "10:00"),
            TaskSummary(id: "2", key: "TSK-15", title: String(localized: "Review the pricing page"), board: "Website", boardId: "b", dueDate: QuickAdd.today()),
            TaskSummary(id: "3", key: "TSK-9", title: String(localized: "Send the March invoices"), board: "Operations", boardId: "b", dueDate: "2000-01-01"),
        ],
        appURL: ServerConfig.production.appURL), linked: true)
}

struct WidgetDueProvider: TimelineProvider {
    func placeholder(in context: Context) -> WidgetDueEntry { .placeholder }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (WidgetDueEntry) -> Void) {
        if context.isPreview { completion(.placeholder); return }
        Task { completion(await Self.loadWithSource().entry) }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<WidgetDueEntry>) -> Void) {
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

    /// The entry, and whether it came from a fresh shared snapshot (no network call).
    static func loadWithSource() async -> (entry: WidgetDueEntry, fromFreshSnapshot: Bool) {
        let saved = SharedStore.loadSnapshot()
        if let saved, saved.today == QuickAdd.today(),
           Date().timeIntervalSince(saved.updatedAt) < snapshotFreshness {
            return (WidgetDueEntry(date: Date(), snapshot: saved, linked: true), true)
        }
        let session = TaskeniSession()
        if let api = session.api(), let r = try? await api.myTasks(due: .today) {
            let snap = WidgetSnapshot(today: r.today ?? QuickAdd.today(), tasks: r.tasks, appURL: session.server.appURL)
            SharedStore.saveSnapshot(snap)
            return (WidgetDueEntry(date: Date(), snapshot: snap, linked: true), false)
        }
        return (WidgetDueEntry(date: Date(), snapshot: saved, linked: saved != nil || session.isLinked, stale: saved != nil), false)
    }
}

// MARK: - Home Screen and StandBy

struct WidgetDueTodayView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WidgetDueEntry

    var body: some View {
        if let snap = entry.snapshot {
            switch family {
            case .systemSmall: WidgetDueSmall(snap: snap, stale: entry.stale)
            // Show as many rows as fit (device size, Dynamic Type), most first.
            case .systemLarge:
                ViewThatFits(in: .vertical) {
                    ForEach([8, 7, 6, 5, 4, 3], id: \.self) { WidgetDueList(snap: snap, stale: entry.stale, limit: $0, showsBoard: true) }
                }
            default:
                ViewThatFits(in: .vertical) {
                    ForEach([4, 3, 2, 1], id: \.self) { WidgetDueList(snap: snap, stale: entry.stale, limit: $0, showsBoard: false) }
                }
            }
        } else {
            WidgetSignedOut()
        }
    }
}

/// Signed out (or no shared token in this build): the mark and how to fix it. Leading in the small
/// widget, centred in the larger ones.
private struct WidgetSignedOut: View {
    @Environment(\.widgetFamily) private var family

    var body: some View {
        Group {
            if family == .systemSmall {
                VStack(alignment: .leading, spacing: 4) {
                    WidgetMark(size: 24)
                    Spacer(minLength: 8)
                    title
                    message
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            } else {
                VStack(spacing: 6) {
                    WidgetMark(size: 28)
                        .padding(.bottom, 4)
                    title
                    message
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .widgetURL(WidgetLinks.home)
        .accessibilityElement(children: .combine)
    }

    private var title: some View {
        Text("Sign In to Taskeni")
            .font(.headline)
            .foregroundStyle(Palette.ink)
    }

    private var message: some View {
        Text("Open the app to see what's due.")
            .font(.caption)
            .foregroundStyle(Palette.secondary)
    }
}

/// Small: the count, how many are overdue, and the first task.
private struct WidgetDueSmall: View {
    let snap: WidgetSnapshot
    let stale: Bool

    var body: some View {
        let open = snap.open
        let overdue = snap.overdueCount
        VStack(alignment: .leading, spacing: 2) {
            WidgetIcon("calendar", size: 20)
                .foregroundStyle(Palette.highlight)
                .widgetAccentable()
            Spacer(minLength: 6)
            Text("\(open.count)")
                .font(.bigNumber(.largeTitle))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .widgetAccentable()
                .contentTransition(.numericText())
            Text(overdue > 0 ? "\(overdue) Overdue" : "Due Today")
                .font(.caption.weight(.semibold))
                .foregroundStyle(overdue > 0 ? Palette.danger : Palette.secondary)
                .widgetAccentable(overdue > 0)
            Group {
                if let first = open.first {
                    Text(first.title)
                        .font(.taskNameSmall)
                        .foregroundStyle(Palette.ink)
                        .lineLimit(stale ? 1 : 2)
                } else {
                    Text("All Clear")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(Palette.success)
                }
            }
            .lineSpacing(1)
            .padding(.top, 8)
            if stale { WidgetStaleNote(updatedAt: snap.updatedAt).padding(.top, 4) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        .widgetURL(open.first.map(WidgetLinks.task) ?? WidgetLinks.home)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Self.spoken(snap))
    }

    static func spoken(_ snap: WidgetSnapshot) -> String {
        let count = snap.open.count
        var parts = [String(localized: "\(count) tasks due today")]
        if snap.overdueCount > 0 { parts.append(String(localized: "\(snap.overdueCount) overdue")) }
        if let first = snap.open.first { parts.append(first.title) }
        return parts.joined(separator: ", ")
    }
}

/// Medium and large: a header and the tasks, each with its completion ring.
private struct WidgetDueList: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let snap: WidgetSnapshot
    let stale: Bool
    let limit: Int
    let showsBoard: Bool

    var body: some View {
        let open = snap.open
        VStack(alignment: .leading, spacing: 0) {
            header(open.count)
                .padding(.bottom, showsBoard ? 10 : 8)
            if open.isEmpty {
                empty
            } else {
                // Rows breathe: a gap between them, as in a system list, rather than touching.
                VStack(alignment: .leading, spacing: showsBoard ? 6 : 4) {
                    ForEach(open.prefix(limit)) { WidgetDueRow(task: $0, today: snap.today, showsBoard: showsBoard) }
                }
                Spacer(minLength: 0)
                footer(hidden: open.count - min(limit, open.count))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(WidgetLinks.home)
    }

    private func header(_ count: Int) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            WidgetIcon("calendar", size: 15)
                .foregroundStyle(Palette.highlight)
                .widgetAccentable()
            Text("Due Today")
                .font(.subheadline.weight(.semibold))
                .foregroundStyle(Palette.ink)
            if snap.overdueCount > 0 {
                Text("\(snap.overdueCount) Overdue")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Palette.danger)
                    .widgetAccentable()
            }
            Spacer(minLength: 4)
            Text("\(count)")
                .font(.bigNumber(.title3))
                .monospacedDigit()
                .foregroundStyle(Palette.ink)
                .widgetAccentable()
                .accessibilityLabel(Text("\(count) tasks"))
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }

    /// Nothing due: a calm well with concentric corners (the widget's own shape, inset).
    private var empty: some View {
        VStack(spacing: 6) {
            WidgetIcon("circle-check", size: 24)
                .foregroundStyle(Palette.success)
                .widgetAccentable()
            Text("All Clear")
                .font(.headline)
                .foregroundStyle(Palette.ink)
            Text("Nothing is due today.")
                .font(.caption)
                .foregroundStyle(Palette.secondary)
            if stale { WidgetStaleNote(updatedAt: snap.updatedAt).padding(.top, 2) }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background {
            if renderingMode == .fullColor {
                ContainerRelativeShape().fill(Palette.successFill)
            }
        }
        .accessibilityElement(children: .combine)
    }

    /// "4 More" (large only: the medium header's count already says how many) and the stale note.
    @ViewBuilder
    private func footer(hidden: Int) -> some View {
        let showsMore = hidden > 0 && showsBoard
        if showsMore || stale {
            HStack(spacing: 8) {
                if showsMore {
                    Text("\(hidden) More")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(Palette.secondary)
                }
                Spacer(minLength: 0)
                if stale { WidgetStaleNote(updatedAt: snap.updatedAt) }
            }
            .padding(.top, 6)
        }
    }
}

/// One task: the completion ring (interactive) and a link to the task with its due status.
private struct WidgetDueRow: View {
    let task: TaskSummary
    let today: String
    let showsBoard: Bool

    var body: some View {
        let status = WidgetDueStatus(task, today: today)
        HStack(spacing: 2) {
            // The ring's 32pt-wide hit area reaches 6pt into the margin, so the ring lines up with the
            // header's text.
            WidgetCompleteButton(task: task)
                .padding(.leading, -6)
            Link(destination: WidgetLinks.task(task)) {
                HStack(spacing: 6) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(task.title)
                            .font(.taskNameSmall)
                            .foregroundStyle(Palette.ink)
                            .lineLimit(1)
                        if showsBoard, !task.board.isEmpty {
                            Text(task.board)
                                .font(.caption2)
                                .foregroundStyle(Palette.tertiary)
                                .lineLimit(1)
                        }
                    }
                    Spacer(minLength: 8)
                    if status.kind != .none {
                        Text(status.text)
                            .font(.caption.weight(status.kind == .overdue ? .semibold : .regular))
                            .monospacedDigit()
                            .foregroundStyle(status.color)
                            .widgetAccentable(status.kind == .overdue)
                            .lineLimit(1)
                    }
                }
                .frame(maxWidth: .infinity, minHeight: 30, alignment: .leading)
                .contentShape(Rectangle())
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text([task.title, showsBoard ? task.board : "", status.spoken].filter { !$0.isEmpty }.joined(separator: ", ")))
        }
        .invalidatableContent()
    }
}

struct DueTodayWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DueToday", provider: WidgetDueProvider()) { entry in
            WidgetDueTodayView(entry: entry)
                .containerBackground(Palette.surface, for: .widget)
        }
        .configurationDisplayName("Due Today")
        .description("See your tasks due today and overdue, and tick them off right here.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Lock Screen

/// Lock Screen (and StandBy's accessory slots): overdue and due counts.
struct DueCountsWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DueCounts", provider: WidgetDueProvider()) { entry in
            WidgetDueCountsView(entry: entry)
                .containerBackground(.clear, for: .widget)
        }
        .configurationDisplayName("Due and Overdue")
        .description("See how many Taskeni tasks are due today and overdue.")
        .supportedFamilies([.accessoryCircular, .accessoryRectangular, .accessoryInline])
    }
}

struct WidgetDueCountsView: View {
    @Environment(\.widgetFamily) private var family
    let entry: WidgetDueEntry

    var body: some View {
        Group {
            if let snap = entry.snapshot {
                counts(snap)
            } else {
                signedOut
            }
        }
        .widgetURL(WidgetLinks.home)
    }

    @ViewBuilder
    private func counts(_ snap: WidgetSnapshot) -> some View {
        let due = snap.dueTodayCount
        let overdue = snap.overdueCount
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                // Icon, count and a short caption; at large text sizes, count and caption only.
                ViewThatFits {
                    VStack(spacing: 0) {
                        WidgetIcon(overdue > 0 ? "triangle-alert" : "calendar", size: 12, weight: 2)
                        Text("\(due + overdue)").font(.title3.weight(.semibold)).monospacedDigit().widgetAccentable()
                        Text(overdue > 0 ? "\(overdue) late" : "due").font(.caption2).lineLimit(1)
                    }
                    VStack(spacing: 0) {
                        Text("\(due + overdue)").font(.title3.weight(.semibold)).monospacedDigit().widgetAccentable()
                        Text(overdue > 0 ? "\(overdue) late" : "due").font(.caption2).lineLimit(1)
                    }
                    Text("\(due + overdue)").font(.title3.weight(.semibold)).monospacedDigit().widgetAccentable()
                }
                .padding(4)
            }
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("\(due) tasks due today, \(overdue) overdue"))
        case .accessoryInline:
            // Inline widgets draw SF Symbols only.
            Label("\(due) due · \(overdue) overdue", systemImage: "checklist")
        default:
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    WidgetIcon("calendar", size: 14, weight: 2)
                    Text("\(due) Due Today")
                }
                .font(.headline)
                .widgetAccentable()
                if let first = snap.open.first {
                    Text(first.title).font(.geist(.subheadline)).lineLimit(1)
                } else {
                    Text("All Clear").font(.subheadline)
                }
                Text(overdue > 0 ? "\(overdue) overdue" : "Nothing overdue")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }

    @ViewBuilder
    private var signedOut: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                WidgetMark(size: 22)
            }
            .accessibilityLabel(Text("Sign in to Taskeni"))
        case .accessoryInline:
            Text("Sign in to Taskeni")
        default:
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 4) {
                    WidgetMark(size: 14)
                    Text("Taskeni")
                }
                .font(.headline)
                .widgetAccentable()
                Text("Open the app to sign in.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityElement(children: .combine)
        }
    }
}
