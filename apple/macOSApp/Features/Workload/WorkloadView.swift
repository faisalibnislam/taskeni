import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

/// Workload: people as rows, weeks as columns. Each cell shows a person's open tasks due that week
/// and their estimated hours; heavy weeks stand out. Click a cell to see its tasks below the grid,
/// then drag a task onto another person (or use Move To) to reassign it.
struct WorkloadView: View {
    @State private var store = WorkloadStore()
    @State private var opened: Opened?
    @State private var dropTarget: String?
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    struct Opened: Equatable {
        let userId: String
        let column: Int
    }

    var body: some View {
        content
            .navigationTitle("Workload")
            .navigationSubtitle(String(localized: "Open tasks by due week"))
            .toolbar {
                ToolbarItem(placement: .automatic) {
                    Button { Task { await store.load() } } label: { Label("Refresh", lucide: "rotate-ccw") }
                        .disabled(store.loading)
                        .help("Refresh (⌘R)")
                }
            }
            .task { await store.load() }
            .workspaceActions(WorkspaceActions(refresh: { Task { await store.load() } }))
    }

    @ViewBuilder private var content: some View {
        if store.loaded {
            let people = store.people
            let today = AppState.shared.today
            let w = Workload.compute(store.tasks, people: people.map(\.id), today: today)
            let titles = [String(localized: "Overdue")] + w.weeks.enumerated().map { i, d in i == 0 ? String(localized: "This Week") : String(localized: "Wk of \(AClock.short(d))") }
                + [String(localized: "Later"), String(localized: "No Date")]
            VStack(spacing: 0) {
                ScrollView([.horizontal, .vertical]) {
                    VStack(alignment: .leading, spacing: 0) {
                        header(titles)
                        if people.isEmpty { TeamEmptyLine(String(localized: "No one in this workspace yet.")).padding(.leading, 8) }
                        ForEach(w.rows) { r in
                            row(r, profile: people.first { $0.id == r.userId }, titles: titles)
                            TeamDivider()
                        }
                    }
                    .padding(20)
                }
                .scrollBounceBehavior(.basedOnSize)
                if let opened, let r = w.rows.first(where: { $0.userId == opened.userId }), r.cells.indices.contains(opened.column) {
                    WorkloadTray(store: store, userId: opened.userId, title: titles[opened.column], tasks: r.cells[opened.column].tasks, people: people) {
                        self.opened = nil
                    }
                    .transition(reduceMotion ? .opacity : .move(edge: .bottom).combined(with: .opacity))
                }
            }
            .background(Palette.background)
            .motion(Motion.standard, value: opened)
        } else if let error = store.error {
            EmptyState(String(localized: "Couldn't Load the Workload"), icon: "cloud-off", message: error) {
                Button("Try Again") { Task { await store.load() } }
            }
        } else {
            ProgressView("Loading the workload…").frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private static let personWidth: CGFloat = 200
    private static let cellWidth: CGFloat = 92

    private func header(_ titles: [String]) -> some View {
        HStack(spacing: 6) {
            Text("Person").frame(width: Self.personWidth, alignment: .leading)
            ForEach(Array(titles.enumerated()), id: \.offset) { _, t in
                Text(t).frame(width: Self.cellWidth, alignment: .leading).lineLimit(1)
            }
            Text("Open").frame(width: 52, alignment: .leading)
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(Palette.secondary)
        .padding(.horizontal, 8)
        .padding(.bottom, 6)
        .accessibilityHidden(true)
    }

    private func row(_ r: Workload.Row, profile p: AccountStore.Profile?, titles: [String]) -> some View {
        let name = p?.name ?? String(localized: "Someone")
        let me = r.userId == AccountStore.shared.me?.id
        let targeted = dropTarget == r.userId
        return HStack(spacing: 6) {
            HStack(spacing: 8) {
                Avatar(name: name, color: p?.color, image: p?.avatar, size: 24)
                Text(me ? String(localized: "\(name) (you)") : name).font(.callout.weight(.medium)).lineLimit(1)
            }
            .frame(width: Self.personWidth, alignment: .leading)
            ForEach(Array(r.cells.enumerated()), id: \.offset) { i, c in
                cell(c, userId: r.userId, column: i, label: "\(name), \(titles[i])")
            }
            Text("\(r.open)").font(.callout.weight(.medium)).monospacedDigit().frame(width: 52, alignment: .leading)
                .accessibilityLabel(String(localized: "\(name): \(r.open) open"))
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .strokeBorder(targeted ? Palette.accent : .clear, style: StrokeStyle(lineWidth: 2, dash: [5, 3]))
                .background(targeted ? Palette.accent.opacity(0.06) : .clear, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .dropDestination(for: TaskDragItem.self) { items, _ in
            if dropTarget == r.userId { dropTarget = nil }
            for item in items {
                guard let t = store.tasks.first(where: { $0.id == item.id }) else { continue }
                store.move(t, from: source(of: t), to: r.userId)
            }
        }
        .onDropSessionUpdated { s in
            switch s.phase {
            case .entering, .active: if dropTarget != r.userId { dropTarget = r.userId }
            default: if dropTarget == r.userId { dropTarget = nil }
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(name)
        .accessibilityIdentifier("workload.row.\(r.userId)")
    }

    /// Whom a dropped task is moved from: the person whose cell is open (the tray's chips), else
    /// its only assignee (a task from a board); with several assignees the new person is added.
    private func source(of t: Workload.Task) -> String {
        if let opened, t.assigneeIds.contains(opened.userId) { return opened.userId }
        return t.assigneeIds.count == 1 ? t.assigneeIds[0] : ""
    }

    private func cell(_ c: Workload.Cell, userId: String, column: Int, label: String) -> some View {
        let open = opened == Opened(userId: userId, column: column)
        let n = c.tasks.count
        return Button {
            opened = open ? nil : Opened(userId: userId, column: column)
        } label: {
            VStack(alignment: .leading, spacing: 1) {
                if n > 0 {
                    Text("\(n)").font(.callout.weight(.medium)).monospacedDigit().foregroundStyle(Palette.ink)
                    if c.minutes > 0 { Text(Workload.hours(c.minutes)).font(.subheadline).foregroundStyle(Palette.secondary).monospacedDigit() }
                } else {
                    Text("—").font(.subheadline).foregroundStyle(Palette.tertiary)
                }
            }
            .padding(.horizontal, 8)
            .frame(width: Self.cellWidth, height: 42, alignment: .leading)
            .background(n == 0 ? Color.clear : c.heavy ? Palette.warningFill : Palette.surface, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 6, style: .continuous)
                    .strokeBorder(open ? Palette.accent : c.heavy ? Palette.warning : Palette.separator, lineWidth: open ? 2 : (c.heavy ? 1 : 0.5))
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(n == 0)
        .help(n == 0 ? "" : String(localized: "Show these \(n) tasks"))
        .accessibilityLabel(label)
        .accessibilityValue([n == 1 ? String(localized: "1 task") : String(localized: "\(n) tasks"), Workload.hours(c.minutes), c.heavy ? String(localized: "heavy") : ""]
            .filter { !$0.isEmpty }.joined(separator: ", "))
        .accessibilityAddTraits(open ? .isSelected : [])
        .accessibilityIdentifier("workload.cell.\(userId).\(column)")
    }
}

/// The old text drag payload ("taskeni-workload:id|from"). Drags now carry a `TaskDragItem`;
/// this stays only until `WorkspaceTests.testWorkloadMoveAndDragPayload` drops its check of it.
struct WorkloadDrag {
    let taskId: String
    let from: String
    static let prefix = "taskeni-workload:"

    var raw: String { "\(Self.prefix)\(taskId)|\(from)" }

    init(taskId: String, from: String) {
        self.taskId = taskId
        self.from = from
    }

    init?(_ raw: String) {
        guard raw.hasPrefix(Self.prefix) else { return nil }
        let parts = raw.dropFirst(Self.prefix.count).split(separator: "|", maxSplits: 1).map(String.init)
        guard parts.count == 2 else { return nil }
        taskId = parts[0]
        from = parts[1]
    }
}

extension TaskDragItem {
    /// A Workload task, dragged onto another person (or out to another app as its link).
    @MainActor
    init(_ t: Workload.Task) {
        self.init(id: t.id, key: t.key, title: t.title, boardId: t.boardId, url: AppState.shared.taskURL(t.boardId, t.id))
    }
}

/// The opened cell's tasks as chips: click one to show it in the task panel, drag it onto another
/// person to reassign it, or use its Move To menu.
private struct WorkloadTray: View {
    let store: WorkloadStore
    let userId: String
    let title: String
    let tasks: [Workload.Task]
    let people: [AccountStore.Profile]
    let close: () -> Void
    @Environment(Router.self) private var router

    var body: some View {
        let name = people.first { $0.id == userId }?.name ?? ""
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("\(name) · \(title)").font(.body.weight(.semibold))
                Text(tasks.count == 1 ? String(localized: "1 task") : String(localized: "\(tasks.count) tasks")).foregroundStyle(Palette.secondary)
                Spacer()
                Button { close() } label: { Image(lucide: "x", size: 13) }
                    .buttonStyle(.icon)
                    .foregroundStyle(Palette.secondary)
                    .keyboardShortcut(.cancelAction)
                    .help("Close")
                    .accessibilityLabel("Close")
            }
            Text("Drag a task onto someone else to reassign it. Moving a task takes \(TeamFormat.first(name)) off it and assigns the person you pick.")
                .font(.subheadline).foregroundStyle(Palette.secondary)
            ScrollView {
                WorkloadFlow(spacing: 8) {
                    ForEach(tasks) { t in chip(t) }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxHeight: 150)
            .scrollBounceBehavior(.basedOnSize)
        }
        .padding(16)
        .background(Palette.surface)
        .overlay(alignment: .top) { Divider() }
        .accessibilityIdentifier("workload.tray")
    }

    private func chip(_ t: Workload.Task) -> some View {
        HStack(spacing: 6) {
            Image(lucide: "grip-vertical", size: 11).foregroundStyle(Palette.tertiary)
            Text(t.key).font(.subheadline).foregroundStyle(Palette.secondary).monospacedDigit()
            Text(t.title).font(.callout).foregroundStyle(Palette.ink).lineLimit(1)
            if let e = t.estimate, e > 0 { Text(Workload.hours(e)).font(.subheadline).foregroundStyle(Palette.tertiary) }
            Menu {
                ForEach(people.filter { $0.id != userId }) { p in
                    Button(p.name) { store.move(t, from: userId, to: p.id) }
                }
            } label: {
                Image(lucide: "user-plus", size: 12)
            }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .menuIndicator(.hidden)
            .fixedSize()
            .help(String(localized: "Move \(t.key) to someone else"))
            .accessibilityLabel(String(localized: "Move \(t.key) to someone else"))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 5)
        .background(Palette.surface, in: Capsule())
        .overlay { Capsule().strokeBorder(Palette.separator, lineWidth: 0.5) }
        .contentShape(Capsule())
        .onTapGesture { router.openTask(t.key) }
        .simultaneousGesture(TapGesture(count: 2).onEnded { router.openTaskPage(t.key) })
        .draggable(TaskDragItem(t)) {
            Text("\(t.key) \(t.title)").font(.callout).padding(.horizontal, 10).padding(.vertical, 5)
                .background(Palette.surface, in: Capsule())
        }
        .contextMenu {
            WorkspaceTaskMenu(key: t.key)
            Divider()
            Menu("Move To") {
                ForEach(people.filter { $0.id != userId }) { p in
                    Button(p.name) { store.move(t, from: userId, to: p.id) }
                }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(t.key), \(t.title)")
        .accessibilityAddTraits(.isButton)
        .accessibilityAction(named: "Show in Task Panel") { router.openTask(t.key) }
        .accessibilityIdentifier("workload.chip.\(t.key)")
    }
}

/// Chips that wrap onto new lines.
private struct WorkloadFlow: Layout {
    var spacing: CGFloat = 8

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 800
        var x: CGFloat = 0, y: CGFloat = 0, line: CGFloat = 0, widest: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            let w = min(size.width, width)
            if x > 0 && x + w > width { y += line + spacing; x = 0; line = 0 }
            x += w + spacing
            widest = max(widest, x - spacing)
            line = max(line, size.height)
        }
        return CGSize(width: proposal.width ?? widest, height: y + line)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, line: CGFloat = 0
        for s in subviews {
            let size = s.sizeThatFits(.unspecified)
            let w = min(size.width, bounds.width)
            if x > bounds.minX && x + w > bounds.maxX { y += line + spacing; x = bounds.minX; line = 0 }
            s.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(width: w, height: size.height))
            x += w + spacing
            line = max(line, size.height)
        }
    }
}
