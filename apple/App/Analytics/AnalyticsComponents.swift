import SwiftUI
#if os(macOS)
import AppKit
import UniformTypeIdentifiers
#endif
import TaskeniKit

/// A titled analytics card: title, a one-line subtitle, an optional trailing control.
struct AnalyticsCard<Content: View, Accessory: View>: View {
    let title: String
    var subtitle: String?
    @ViewBuilder var accessory: () -> Accessory
    @ViewBuilder var content: () -> Content
    @Environment(\.horizontalSizeClass) private var hSize

    init(_ title: String, subtitle: String? = nil, @ViewBuilder accessory: @escaping () -> Accessory = { EmptyView() }, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.subtitle = subtitle
        self.accessory = accessory
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                VStack(alignment: .leading, spacing: 3) {
                    WebSectionTitle(text: title)
                    if let subtitle { Text(subtitle).font(.geist(size: 12, relativeTo: .caption)).foregroundStyle(Theme.ink3) }
                }
                Spacer(minLength: 8)
                accessory()
            }
            content()
        }
        .padding(hSize == .regular ? 24 : 16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .webPanel()
    }
}

/// A big number with a caption, in the web's display style.
struct BigNumber: View {
    let value: String
    let caption: String
    var tone: Color = Theme.ink

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(value).font(.display(44)).tracking(-2).foregroundStyle(tone)
                .monospacedDigit()
            Text(caption).font(.geist(.footnote)).foregroundStyle(Theme.ink2)
        }
        .accessibilityElement(children: .combine)
    }
}

/// A small count tile (Done 4, Missed this week 2…) that opens the tasks behind it.
struct CountTile: View {
    let label: String
    let value: Int
    let tone: Color
    var hint: String?
    var action: (() -> Void)?

    var body: some View {
        Button { action?() } label: {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    Circle().fill(tone).frame(width: 8, height: 8)
                    Text(label).font(.geist(.footnote).weight(.medium)).foregroundStyle(Theme.ink2).lineLimit(2)
                }
                Text("\(value)").font(.geist(.title2).weight(.semibold)).foregroundStyle(Theme.ink).monospacedDigit()
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Theme.muted.opacity(0.6), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(action == nil || value == 0)
        .accessibilityLabel("\(label): \(value)")
        .accessibilityHint(hint ?? (value > 0 ? "Shows these tasks" : ""))
    }
}

/// One labelled row with a count and a stacked-bar share, opening its tasks.
struct ShareRow: View {
    let label: String
    let count: Int
    let total: Int
    let tone: Color
    var action: (() -> Void)?

    var body: some View {
        Button { action?() } label: {
            HStack(spacing: 10) {
                Circle().fill(tone).frame(width: 8, height: 8)
                Text(label).font(.geist(.subheadline)).foregroundStyle(Theme.ink)
                Spacer()
                Text("\(count)").font(.geist(.subheadline).weight(.semibold)).foregroundStyle(Theme.ink).monospacedDigit()
                if count > 0 && action != nil { Image(systemName: "chevron.right").font(.geist(.caption2).weight(.semibold)).foregroundStyle(Theme.ink3) }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(count == 0 || action == nil)
        .accessibilityLabel("\(label): \(count) of \(total)")
    }
}

/// The thin stacked bar at the top of a share tile.
struct StackedBar: View {
    let parts: [(Int, Color)]

    var body: some View {
        let total = max(1, parts.reduce(0) { $0 + $1.0 })
        GeometryReader { geo in
            HStack(spacing: 2) {
                ForEach(parts.indices.filter { parts[$0].0 > 0 }, id: \.self) { i in
                    parts[i].1.frame(width: max(3, (geo.size.width - CGFloat(parts.count * 2)) * CGFloat(parts[i].0) / CGFloat(total)))
                }
            }
        }
        .frame(height: 10)
        .background(Theme.muted, in: Capsule())
        .clipShape(Capsule())
        .accessibilityHidden(true)
    }
}

/// What a tap on a number opens: a titled list of tasks.
struct AnalyticsTaskSet: Identifiable {
    let id = UUID()
    let title: String
    let tasks: [AData.Task]
}

/// The tasks behind a number, open first, grouped by board when they span several.
struct AnalyticsTaskList: View {
    let set: AnalyticsTaskSet
    let boards: [String: AData.Board]
    let today: String
    let open: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var shown: [AData.Task] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        let all = TeamAnalytics.sorted(set.tasks)
        return q.isEmpty ? all : all.filter { $0.title.lowercased().contains(q) || $0.key.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            Group {
                if set.tasks.isEmpty {
                    EmptyState(icon: "checkmark.circle", title: "Nothing here", message: "No tasks match this number right now.")
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List {
                        let groups = Dictionary(grouping: shown, by: \.boardId)
                        let ids = groups.keys.sorted { (boards[$0]?.name ?? "") < (boards[$1]?.name ?? "") }
                        if ids.count > 1 {
                            ForEach(ids, id: \.self) { id in
                                Section(boards[id]?.name ?? "Board") { ForEach(groups[id] ?? []) { row($0) } }
                            }
                        } else {
                            ForEach(shown) { row($0) }
                        }
                    }
                    .groupedList()
                    .modifier(SearchIfLong(enabled: set.tasks.count > 6, query: $query))
                }
            }
            .navigationTitle(set.title)
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 460, minHeight: 420)
        #endif
    }

    private func row(_ t: AData.Task) -> some View {
        Button {
            dismiss()
            open(t.key)
        } label: {
            HStack(spacing: 10) {
                Image(systemName: t.done ? "checkmark.circle.fill" : "circle")
                    .foregroundStyle(t.done ? Theme.success : Theme.ink3)
                    .accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text(t.title).font(.geist(.body)).foregroundStyle(Theme.ink).lineLimit(2)
                        .strikethrough(t.done, color: Theme.ink3)
                    HStack(spacing: 6) {
                        Text("\(t.key) · \(boards[t.boardId]?.name ?? "Board")").foregroundStyle(Theme.ink3)
                        if let due = Self.dueText(t, today: today) {
                            Text(due.text).foregroundStyle(due.late ? Theme.danger : Theme.ink2)
                        }
                    }
                    .font(.geist(.footnote))
                }
                Spacer(minLength: 6)
                PriorityFlag(priority: t.priority)
                AssigneeFaces(ids: t.assigneeIds)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .cardRow()
    }

    static func dueText(_ t: AData.Task, today: String) -> (text: String, late: Bool)? {
        guard let due = t.dueDate, let d = DueText.days(from: today, to: due) else { return nil }
        if t.done { return (DueText.label(due, today: today), false) }
        switch d {
        case ..<0: return ("\(-d) \(d == -1 ? "day" : "days") late", true)
        case 0: return ("Today", false)
        case 1: return ("Tomorrow", false)
        case 2...6: return ("In \(d) days", false)
        default: return (DueText.label(due, today: today), false)
        }
    }
}

private struct SearchIfLong: ViewModifier {
    let enabled: Bool
    @Binding var query: String
    func body(content: Content) -> some View {
        if enabled { content.searchable(text: $query, prompt: "Search these tasks") } else { content }
    }
}

/// Up to three assignee faces.
struct AssigneeFaces: View {
    let ids: [String]
    var size: CGFloat = 22

    var body: some View {
        let users = AccountStore.shared.users
        HStack(spacing: -size * 0.3) {
            ForEach(ids.prefix(3), id: \.self) { id in
                let p = users[id]
                Avatar(name: p?.name ?? "?", color: p?.color ?? "gray", image: p?.avatar, size: size)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(ids.isEmpty ? "No one assigned" : "Assigned to " + ids.compactMap { users[$0]?.name }.joined(separator: ", "))
    }
}

// MARK: - CSV

/// RFC 4180 CSV, like src/shared/csv.ts `toCsv`: a BOM for Excel, quoted cells when needed, and
/// cells that would start a spreadsheet formula prefixed with an apostrophe.
enum CSVText {
    static func make(_ rows: [[String]]) -> String {
        "\u{FEFF}" + rows.map { $0.map(cell).joined(separator: ",") }.joined(separator: "\r\n") + "\r\n"
    }

    private static func cell(_ raw: String) -> String {
        var s = raw
        if let f = s.first, "=+-@\t\r".contains(f), s.wholeMatch(of: /-\d+(\.\d+)?/) == nil { s = "'" + s }
        if s.contains(where: { "\",\r\n".contains($0) }) || s.hasPrefix(" ") || s.hasSuffix(" ") {
            s = "\"" + s.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return s
    }

    /// Writes the CSV to a temporary file named like the web's download.
    static func file(named name: String, rows: [[String]]) throws -> URL {
        let safe = name.replacing(/[^\w.-]+/, with: "-")
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(safe + ".csv")
        try make(rows).data(using: .utf8)?.write(to: url, options: .atomic)
        return url
    }

    #if os(macOS)
    /// The Mac's Save dialog, starting in Downloads, as in Settings › Your data.
    @MainActor
    static func save(_ file: URL) {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = file.lastPathComponent
        panel.allowedContentTypes = [.commaSeparatedText]
        panel.directoryURL = FileManager.default.urls(for: .downloadsDirectory, in: .userDomainMask).first
        guard panel.runModal() == .OK, let dest = panel.url else { return }
        try? FileManager.default.removeItem(at: dest)
        try? FileManager.default.copyItem(at: file, to: dest)
        NSWorkspace.shared.activateFileViewerSelecting([dest])
    }
    #endif
}

struct CSVFile: Identifiable {
    let url: URL
    var id: URL { url }
}
