import SwiftUI
import TaskeniKit

/// Your tasks: All, Overdue, Due Soon and No Date, as a deck of cards (one task at a time, ← and →
/// to move) or a list of task rows. See All opens My Tasks.
struct HomeTasksCard: View {
    let home: HomeData?
    @AppStorage("homeDueTab") private var tab = "all"
    @AppStorage("homeDueView") private var view = "list"
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var focusedRow: String?

    private static let tabs: [(value: String, label: LocalizedStringKey)] = [("all", "All"), ("overdue", "Overdue"), ("soon", "Due Soon"), ("none", "No Date")]
    static let listCount = 8

    var body: some View {
        let list = home.map { HomeFormat.tasks($0, tab: tab) } ?? []
        VStack(alignment: .leading, spacing: 12) {
            HomeCardHeader(String(localized: "Your Tasks")) {
                HStack(spacing: 8) {
                    Picker("View", selection: $view.motion()) {
                        Label("Cards", lucide: "layout-grid").tag("focus")
                        Label("List", lucide: "list").tag("list")
                    }
                    .pickerStyle(.segmented)
                    .labelStyle(.iconOnly)
                    .labelsHidden()
                    .fixedSize()
                    .help("Show as cards or a list")
                    .accessibilityIdentifier("home.tasks.view")
                    Button("See All") { router.openMyTasks() }
                        .buttonStyle(.cardLink)
                        .accessibilityIdentifier("home.tasks.seeAll")
                }
            }
            picker
            if home == nil {
                ForEach(0..<3, id: \.self) { _ in
                    TaskRowContent(title: "Loading a task title", done: false, board: "Board")
                }
                .redacted(reason: .placeholder)
            } else if list.isEmpty {
                empty
            } else if view == "focus" {
                HomeTaskDeck(tasks: list)
                    .id(tab)
            } else {
                let shown = Array(list.prefix(Self.listCount))
                VStack(alignment: .leading, spacing: 0) {
                    ForEach(shown) { t in
                        if t.id != list.first?.id { Divider().padding(.horizontal, 8) }
                        HomeTaskRow(task: t)
                            .focused($focusedRow, equals: t.id)
                    }
                }
                .padding(.horizontal, -8)
                // ↑ and ↓ move between the rows once one has keyboard focus.
                .onKeyPress(keys: [.upArrow, .downArrow]) { press in
                    guard let current = focusedRow, let i = shown.firstIndex(where: { $0.id == current }) else { return .ignored }
                    let next = press.key == .upArrow ? i - 1 : i + 1
                    guard shown.indices.contains(next) else { return .handled }
                    focusedRow = shown[next].id
                    return .handled
                }
                if list.count > Self.listCount {
                    Button(String(localized: "See \(list.count - Self.listCount) More in My Tasks")) { router.openMyTasks() }
                        .buttonStyle(.cardLink)
                }
            }
        }
        .homeCard()
        .homeCardID("home.tasks")
    }

    @ViewBuilder private var picker: some View {
        let p = Picker("Show", selection: $tab.motion()) {
            ForEach(Self.tabs, id: \.value) { Text($0.label).tag($0.value) }
        }
        if typeSize.isAccessibilitySize {
            p.pickerStyle(.menu).fixedSize()
        } else {
            p.pickerStyle(.segmented).labelsHidden()
                .accessibilityIdentifier("home.tasks.tab")
        }
    }

    private var empty: some View {
        let copy: (String, String?) = switch tab {
        case "overdue": (String(localized: "Nothing overdue"), String(localized: "Every task assigned to you is still inside its due date."))
        case "soon": (String(localized: "Nothing due this week"), nil)
        case "none": (String(localized: "Everything has a date"), String(localized: "Every open task assigned to you carries a due date."))
        default: (String(localized: "Nothing assigned to you"), String(localized: "Tasks assigned to you show up here, overdue first."))
        }
        return VStack(alignment: .leading, spacing: 4) {
            Text(copy.0).font(.subheadline.weight(.semibold)).foregroundStyle(Palette.ink)
            if let m = copy.1 { Text(m).font(.subheadline).foregroundStyle(Palette.secondary) }
        }
        .frame(maxWidth: .infinity, minHeight: 60, alignment: .leading)
        .accessibilityElement(children: .combine)
    }
}

/// One task at a time on a card coloured by its due date, with up to two cards peeking behind and
/// the next two tasks listed under it. ← and → (or the chevrons) move through the deck, which wraps.
struct HomeTaskDeck: View {
    let tasks: [TaskSummary]
    @State private var index = 0
    @State private var forward = true
    @FocusState private var focused: Bool
    @Environment(Router.self) private var router
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let n = tasks.count
        let i = n == 0 ? 0 : index % n
        let current = tasks[i]
        let state = AppState.shared
        let look = HomeDueLook(current, today: state.today)
        VStack(alignment: .leading, spacing: 10) {
            ZStack(alignment: .top) {
                // The cards behind.
                ForEach((1...2).reversed(), id: \.self) { depth in
                    if n > depth {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(HomeDueLook(tasks[(i + depth) % n], today: state.today).fill)
                            .opacity(depth == 1 ? 0.7 : 0.4)
                            .padding(.horizontal, CGFloat(depth) * 10)
                            .offset(y: CGFloat(depth) * 6)
                    }
                }
                front(current, look: look, position: i, count: n)
                    .id(current.id)
                    .transition(reduce ? .opacity : .asymmetric(
                        insertion: .move(edge: forward ? .trailing : .leading).combined(with: .opacity),
                        removal: .move(edge: forward ? .leading : .trailing).combined(with: .opacity)))
            }
            .padding(.bottom, n > 1 ? 12 : 0)
            .clipped()

            if n > 1 {
                VStack(spacing: 0) {
                    ForEach(1..<min(3, n), id: \.self) { step in
                        let t = tasks[(i + step) % n]
                        HomeLinkRow(chevron: false, action: { move(by: step) }) {
                            Circle().fill(HomeDueLook(t, today: state.today).ink).frame(width: 7, height: 7)
                            Text(t.title).font(.taskNameSmall).foregroundStyle(Palette.ink).lineLimit(1)
                            Spacer(minLength: 8)
                            Text(t.dueDate.map(DueText.short) ?? String(localized: "No date"))
                                .font(.subheadline).foregroundStyle(Palette.secondary)
                        }
                        .accessibilityHint("Shows this task on the card")
                    }
                }
                .padding(.horizontal, -8)
            }
        }
        .focusable()
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(.leftArrow) { move(by: -1); return .handled }
        .onKeyPress(.rightArrow) { move(by: 1); return .handled }
        .onKeyPress(.return) { router.openTask(current.ref); return .handled }
        .onChange(of: tasks.count) { _, c in if index >= c { index = 0 } }
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("home.deck")
    }

    private func front(_ t: TaskSummary, look: HomeDueLook, position: Int, count: Int) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                HomeTag(text: look.chip, ink: look.ink, fill: Palette.surface.opacity(0.7))
                if count > 1 {
                    HomeTag(text: String(localized: "\(position + 1) of \(count)"), ink: Palette.secondary, fill: Palette.surface.opacity(0.7))
                }
                Spacer()
                Button { move(by: -1) } label: { Image(lucide: "chevron-left", size: 14) }
                    .buttonStyle(.icon)
                    .foregroundStyle(Palette.secondary)
                    .disabled(count <= 1)
                    .help("Previous task (←)")
                    .accessibilityLabel("Previous task")
                Button { move(by: 1) } label: { Image(lucide: "chevron-right", size: 14) }
                    .buttonStyle(.icon)
                    .foregroundStyle(Palette.secondary)
                    .disabled(count <= 1)
                    .help("Next task (→)")
                    .accessibilityLabel("Next task")
            }
            Button { router.openTask(t.ref) } label: {
                Text(t.title)
                    .font(.geist(.title3, weight: .medium))
                    .foregroundStyle(Palette.ink)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .topLeading)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .simultaneousGesture(TapGesture(count: 2).onEnded { router.openTaskPage(t.ref) })
            .accessibilityHint("Shows the task in the panel")
            Text([t.board, t.dueDate.map { String(localized: "due \(DueText.short($0))") }].compactMap { $0 }.filter { !$0.isEmpty }.joined(separator: " · "))
                .font(.subheadline)
                .foregroundStyle(Palette.secondary)
                .lineLimit(1)
            HStack(spacing: 8) {
                Button {
                    AppState.shared.toggleDone(t)
                } label: {
                    Label(t.done ? "Mark as Not Done" : "Mark as Done", lucide: t.done ? "rotate-ccw" : "circle-check")
                }
                .accessibilityIdentifier("home.deck.done")
                Button { router.openTaskPage(t.ref) } label: { Label("Open", lucide: "arrow-up-right") }
                    .accessibilityIdentifier("home.deck.open")
                Spacer()
                if !t.assignees.isEmpty { AvatarStack(names: t.assignees, size: 20) }
            }
            .buttonStyle(.bordered)
            .controlSize(.small)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 150, alignment: .topLeading)
        .background(look.fill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .background(Palette.surface, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .contextMenu { TaskMenuItems(task: t) }
        .accessibilityElement(children: .contain)
        .accessibilityLabel(Text(t.title))
    }

    private func move(by step: Int) {
        let n = tasks.count
        guard n > 1 else { return }
        forward = step > 0
        Motion.perform(Motion.snappy) { index = ((index + step) % n + n) % n }
        Haptics.select()
    }
}
