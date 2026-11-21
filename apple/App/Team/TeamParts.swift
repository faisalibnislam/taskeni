import SwiftUI
import TaskeniKit

// Pieces shared by the Team page and the 1:1 page, matching src/app-view/features/team/TeamPage.jsx.

enum Band {
    static let order = ["support", "track", "great"]

    static func label(_ b: String) -> String {
        switch b {
        case "support": return "Needs support"
        case "great": return "Doing great"
        case "new": return "Not enough to judge"
        default: return "On track"
        }
    }

    static func rule(_ b: String) -> String {
        switch b {
        case "support": return "Under 60% on time, or 3 or more overdue now"
        case "great": return "90% or more on time, and nothing overdue now"
        case "new": return "Fewer than 5 tasks due in this period"
        default: return "Between the other two"
        }
    }

    /// BAND_LOOK: ink, fill, bar.
    static func look(_ b: String) -> (ink: Color, fill: Color, bar: Color) {
        switch b {
        case "support": return (TK.danger, TK.dangerSubtle, TK.stateDanger)
        case "great": return (TK.success, TK.successSubtle, TK.stateSuccess)
        case "new": return (TK.ink2, TK.muted, TK.ink3)
        default: return (TK.ink, TK.muted, TK.stateInfo)
        }
    }
}

enum Health {
    static func look(_ s: String) -> (label: String, ink: Color, fill: Color, rank: Int) {
        switch s {
        case "risk": return ("At risk", TK.danger, TK.dangerSubtle, 0)
        case "attention": return ("Needs attention", TK.warning, TK.warningSubtle, 1)
        default: return ("On track", TK.success, TK.successSubtle, 2)
        }
    }
}

struct BandTag: View {
    let band: String
    var body: some View {
        let l = Band.look(band)
        TKTag(text: Band.label(band), fill: l.fill, ink: l.ink)
    }
}

struct HealthTag: View {
    let status: String
    var body: some View {
        let l = Health.look(status)
        TKTag(text: l.label, fill: l.fill, ink: l.ink)
    }
}

/// "12m" or "1.5h", as the web's fmtMin.
func fmtMinutes(_ m: Double) -> String {
    m >= 60 ? "\((m / 60 * 10).rounded() / 10)h".replacingOccurrences(of: ".0h", with: "h") : "\(Int(m.rounded()))m"
}

/// A person in the ranking: photo, name, why they're in their band, and their on-time rate.
struct TeamPersonRow: View {
    let record: TeamScreen.Record
    let open: () -> Void

    var body: some View {
        let p = TeamStore.shared.profile(record.userId)
        Button(action: open) {
            HStack(spacing: 12) {
                Avatar(name: p.name, color: p.color, image: p.avatar, size: 28)
                VStack(alignment: .leading, spacing: 3) {
                    Text(p.name).font(TK.Font.secondaryMedium).foregroundStyle(TK.ink).lineLimit(1)
                    Text(record.reason).font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(2)
                }
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(record.rate.map { "\(Int(($0 * 100).rounded()))%" } ?? "—")
                        .font(TK.Font.title).monospacedDigit()
                        .tracking(-0.6)
                        .foregroundStyle(record.overdueNow >= 3 ? TK.danger : TK.ink)
                    Text(record.due > 0 ? "\(record.onTime) of \(record.due)" : "on time").font(TK.Font.meta).foregroundStyle(TK.ink3)
                }
                TKIcon("chevron-right", size: 14).foregroundStyle(TK.ink3)
            }
            .padding(.leading, 12)
            .padding(.trailing, 12)
            .padding(.vertical, 12)
            .tkRow()
            .contentShape(Rectangle())
        }
        .buttonStyle(TKPressStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint("Opens \(p.name)'s 1:1 page")
    }
}

/// Rows shrink a touch and darken when pressed (the web's hover on rows).
/// `radius` matches the label's own corner (0 for square rows); full-width rows pass
/// `scales: false`, since shrinking an edge-to-edge row pulls it off the screen edges.
struct TKPressStyle: ButtonStyle {
    var radius: CGFloat = TK.R.xxl
    var scales = true

    func makeBody(configuration: Configuration) -> some View {
        TKHover { hovered in body(configuration, hovered: hovered) }
    }

    private func body(_ configuration: Configuration, hovered: Bool) -> some View {
        let pressed = configuration.isPressed
        // `TK.ink` flips with the appearance, so the tint darkens in light mode and lightens in
        // dark mode (the fixed dark ink was invisible on dark surfaces).
        return configuration.label
            .overlay(
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(TK.ink.opacity(pressed ? 0.06 : hovered ? 0.035 : 0))
                    .allowsHitTesting(false)
            )
            .scaleEffect(scales && pressed ? TK.Motion.pressScale : 1)
            .animation(TK.Motion.press(pressed), value: pressed)
    }
}

/// A task as a line: title, key · board · list (or a custom detail), due badge, and trailing controls.
struct TeamTaskLine<Trailing: View>: View {
    let task: TeamScreen.TaskRow
    var detail: String? = nil
    var detailTone: Color = TK.ink3
    var showsDue = true
    @ViewBuilder var trailing: () -> Trailing
    @Environment(Router.self) private var router

    var body: some View {
        let store = TeamStore.shared
        HStack(spacing: 8) {
            Button { router.openTask(task.key) } label: {
                VStack(alignment: .leading, spacing: 3) {
                    Text(task.title).font(TK.Font.taskTitleSmMedium).foregroundStyle(TK.ink).lineLimit(2)
                    HStack(spacing: 8) {
                        Text(detail ?? [task.key, store.boardName(task.boardId), task.list].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(TK.Font.meta).foregroundStyle(detailTone).lineLimit(1)
                        if showsDue, let due = task.dueDate, let today = store.screen?.today {
                            TKDueBadge(due: due, today: today, done: task.done)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint("Opens the task")
            trailing()
        }
        .padding(.leading, 12)
        .padding(.trailing, 4)
        .padding(.vertical, 8)
        .frame(minHeight: 52)
        .tkRow()
    }
}

extension TeamTaskLine where Trailing == EmptyView {
    init(task: TeamScreen.TaskRow, detail: String? = nil) { self.init(task: task, detail: detail) { EmptyView() } }
}

/// The nudge bell (DS.IconButton "bell"): notifies whoever has the task.
struct NudgeButton: View {
    let task: TeamScreen.TaskRow
    var body: some View {
        let store = TeamStore.shared
        let first = task.assigneeIds.first { $0 != store.screen?.me }.map { store.profile($0).name.split(separator: " ").first.map(String.init) ?? "" } ?? "the assignee"
        TKIconButton(icon: "bell", label: "Nudge \(first) about this", size: .sm) { store.nudge(task) }
            .disabled(!store.canNudge(task))
    }
}

/// A titled list of tasks in a sheet (a deadline day, a grid cell, overdue work).
struct TaskSet: Identifiable {
    let id = UUID()
    let title: String
    let tasks: [TeamScreen.TaskRow]
}

struct TaskSetList: View {
    let set: TaskSet
    @Environment(\.tkDismiss) private var dismiss
    @Environment(Router.self) private var router

    var body: some View {
        ScrollView {
            LazyVStack(spacing: 8) {
                ForEach(set.tasks) { t in
                    Button {
                        dismiss()
                        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { router.openTask(t.key) }
                    } label: {
                        HStack(spacing: 8) {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(t.title).font(TK.Font.taskTitleSmMedium).foregroundStyle(TK.ink).lineLimit(2)
                                Text([t.key, TeamStore.shared.boardName(t.boardId), t.list].filter { !$0.isEmpty }.joined(separator: " · "))
                                    .font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1)
                            }
                            Spacer(minLength: 6)
                            if let due = t.dueDate, let today = TeamStore.shared.screen?.today { TKDueBadge(due: due, today: today, done: t.done) }
                            PeopleStack(ids: t.assigneeIds)
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 12)
                        .tkRow()
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TKPressStyle())
                }
                if set.tasks.isEmpty { TKEmptyState(icon: "circle-check", title: "Nothing here") }
            }
            .padding(16)
        }
        .frame(maxHeight: 560)
        .fixedSize(horizontal: false, vertical: true)
    }
}

/// Up to `max` overlapping photos (DS.AvatarGroup).
struct PeopleStack: View {
    let ids: [String]
    var size: CGFloat = 20
    var max = 2

    var body: some View {
        HStack(spacing: -size * 0.3) {
            ForEach(ids.prefix(max), id: \.self) { id in
                let p = TeamStore.shared.profile(id)
                Avatar(name: p.name, color: p.color, image: p.avatar, size: size)
                    .overlay(Circle().strokeBorder(TK.surface, lineWidth: 1.5))
            }
            if ids.count > max {
                Text("+\(ids.count - max)").font(TK.Font.caption).foregroundStyle(TK.ink2)
                    .frame(width: size, height: size).background(TK.muted, in: Circle())
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ids.map { TeamStore.shared.profile($0).name }.joined(separator: ", "))
    }
}
