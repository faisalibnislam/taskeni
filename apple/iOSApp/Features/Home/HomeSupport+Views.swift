import SwiftUI
import TaskeniKit

// Small pieces Home's cards share: number formats, the track-record bands, board health, the
// converters from Home's own task rows to `TaskSummary`, and the card chrome (header with an
// optional info popover).

/// Formats and lookups for Home's cards. No views.
enum HomeFormat {
    /// "12m", "1.5h", "2h" (the web's fmtMinutes).
    static func minutes(_ m: Int) -> String {
        if m >= 60 {
            let h = (Double(m) / 60 * 10).rounded() / 10
            return h == h.rounded() ? String(localized: "\(Int(h))h") : String(localized: "\(h.formatted(.number.precision(.fractionLength(1))))h")
        }
        return String(localized: "\(m)m")
    }

    /// A track-record band's name and the rule behind it.
    static func band(_ b: String) -> (label: String, rule: String, color: Color) {
        switch b {
        case "support": (String(localized: "Needs support"), String(localized: "Under 60% on time, or 3 or more overdue now"), Palette.danger)
        case "great": (String(localized: "Doing great"), String(localized: "90% or more on time, and nothing overdue now"), Palette.success)
        case "new": (String(localized: "Not enough to judge"), String(localized: "Fewer than 5 tasks due in this period"), Palette.secondary)
        default: (String(localized: "On track"), String(localized: "Between the other two"), Palette.ink)
        }
    }

    /// A board's health: risk, attention or good.
    static func health(_ s: String) -> (label: String, ink: Color, fill: Color) {
        switch s {
        case "risk": (String(localized: "At risk"), Palette.danger, Palette.dangerFill)
        case "attention": (String(localized: "Needs attention"), Palette.warning, Palette.warningFill)
        default: (String(localized: "On track"), Palette.success, Palette.successFill)
        }
    }

    /// "Tue" for a "yyyy-MM-dd" day (UTC, as due dates are).
    static func weekday(_ iso: String) -> String {
        guard let d = DueText.date(iso) else { return iso }
        return d.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: "UTC")!).weekday(.abbreviated))
    }

    /// The day of the month of a "yyyy-MM-dd" day.
    static func dayOfMonth(_ iso: String) -> String {
        String(Int(iso.suffix(2)) ?? 0)
    }

    /// A person's first name from their id (for "Holding up … for Dana").
    @MainActor static func firstName(_ id: String) -> String? {
        let name = AccountStore.shared.users[id]?.name ?? AppState.shared.people.first { $0.id == id }?.name
        return name?.split(separator: " ").first.map(String.init)
    }

    @MainActor static func fullName(_ id: String) -> String? {
        AccountStore.shared.users[id]?.name ?? AppState.shared.people.first { $0.id == id }?.name
    }

    /// One of Home's own task rows as a `TaskSummary`, so it can use the shared row and actions.
    @MainActor static func summary(_ t: MyHomeData.TaskRow) -> TaskSummary {
        TaskSummary(id: t.id, key: t.key, title: t.title, board: t.board, boardId: t.boardId, list: t.list,
                    assignees: t.assigneeIds.compactMap(fullName), priority: t.priority ?? "none",
                    dueDate: t.dueDate, dueTime: t.dueTime, done: t.done)
    }

    /// Home's task lists by the Your tasks tab: overdue, due soon (today and the next 7 days), no
    /// date, or all three (later tasks with a date aren't on Home).
    static func tasks(_ h: HomeData, tab: String) -> [TaskSummary] {
        switch tab {
        case "overdue": h.overdue
        case "soon": h.dueToday + h.upcoming
        case "none": h.later.filter { $0.dueDate == nil }
        default: h.overdue + h.dueToday + h.upcoming + h.later.filter { $0.dueDate == nil }
        }
    }
}

/// A card's title with an optional "About this card" popover, a note under it, and a trailing
/// control. At accessibility sizes the control moves under the title.
struct HomeCardHeader<Trailing: View>: View {
    let title: String
    var note: String? = nil
    var info: String? = nil
    @ViewBuilder var trailing: Trailing
    @Environment(\.dynamicTypeSize) private var typeSize
    @State private var showsInfo = false

    init(_ title: String, note: String? = nil, info: String? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.note = note
        self.info = info
        self.trailing = trailing()
    }

    var body: some View {
        let layout = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 8)) : AnyLayout(HStackLayout(alignment: .center, spacing: 8))
        layout {
            VStack(alignment: .leading, spacing: 2) {
                HStack(spacing: 2) {
                    Text(title)
                        .font(.headline)
                        .foregroundStyle(Palette.ink)
                        .accessibilityAddTraits(.isHeader)
                    if let info {
                        Button { showsInfo = true } label: {
                            Icon("info", size: 16, relativeTo: .headline)
                                .foregroundStyle(Palette.secondary)
                                .frame(minWidth: 44, minHeight: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(String(localized: "About \(title)"))
                        .popover(isPresented: $showsInfo) {
                            Text(info)
                                .font(.subheadline)
                                .foregroundStyle(Palette.ink)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding()
                                .frame(idealWidth: 300)
                                .presentationCompactAdaptation(.popover)
                        }
                        .padding(.vertical, -12)
                    }
                }
                if let note {
                    Text(note).font(.subheadline).foregroundStyle(Palette.secondary)
                }
            }
            if !typeSize.isAccessibilitySize { Spacer(minLength: 8) }
            trailing
        }
    }
}

/// A row inside a card that opens something: content, then a chevron. 44pt tall at least.
struct HomeLinkRow<Content: View>: View {
    let action: () -> Void
    @ViewBuilder var content: Content

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                content
                Spacer(minLength: 4)
                Image(lucide: "chevron-right", size: 16)
                    .foregroundStyle(Palette.tertiary)
                    .accessibilityHidden(true)
            }
            .padding(.vertical, 8)
            .frame(minHeight: Metrics.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// A small status capsule ("At risk", "3 unread").
struct HomeTag: View {
    let text: String
    var ink: Color = Palette.secondary
    var fill: Color = Palette.raised

    var body: some View {
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(ink)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(fill, in: Capsule())
            .lineLimit(1)
    }
}

/// A list of rows inside a card, with hairlines between them.
struct HomeRows<Data: RandomAccessCollection, Row: View>: View where Data.Element: Identifiable {
    let data: Data
    @ViewBuilder var row: (Data.Element) -> Row

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            ForEach(data) { item in
                if item.id != data.first?.id { Divider() }
                row(item)
            }
        }
    }
}

/// A short message in a card when it has nothing to show.
struct HomeCardEmpty: View {
    let text: String
    var icon: String = "circle-check"

    var body: some View {
        Label {
            Text(text).font(.subheadline).foregroundStyle(Palette.secondary)
        } icon: {
            Icon(icon, size: 18, relativeTo: .subheadline).foregroundStyle(Palette.tertiary)
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
    }
}

extension View {
    /// Names a card for UI tests while keeping its children's own identifiers (an identifier on a
    /// plain container would be copied onto every child).
    func homeCardID(_ id: String) -> some View {
        accessibilityElement(children: .contain).accessibilityIdentifier(id)
    }
}
