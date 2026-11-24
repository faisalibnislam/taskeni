import AppKit
import SwiftUI
import TaskeniKit

/// A task in the menu bar's lists: the circle completes it, a click (or Return when it has keyboard
/// focus) opens it in Taskeni, the calendar button (on hover or focus) and the right-click menu
/// move its due date or copy it.
struct MenuTaskRow: View {
    let task: TaskSummary
    let model: AppModel
    /// Show the due day in the details line (Overdue); Today and Upcoming group by day instead.
    var showsDay = false
    let open: (URL) -> Void

    @State private var hovering = false
    @State private var pickingDate = false
    @State private var picked = Date()
    @FocusState private var rowFocused: Bool
    @FocusState private var menuFocused: Bool

    private var today: String { model.todayISO }
    private var isOverdue: Bool { !task.done && (task.dueDate ?? today) < today }
    private var boardHex: String? { model.boards.first { $0.id == task.boardId }?.colorHex }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Button(action: toggleDone) {
                Image(systemName: task.done ? "checkmark.circle.fill" : "circle")
                    .font(.system(size: 16))
                    .foregroundStyle(task.done ? AnyShapeStyle(MacTheme.accentColor) : AnyShapeStyle(priorityTint))
                    .contentTransition(.symbolEffect(.replace))
                    // A 24pt target (the Mac's minimum is 20).
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            // Keep the 16pt glyph level with the title's first line; the extra target reaches into
            // the row's padding.
            .alignmentGuide(.top) { $0[.top] + 4 }
            .help(task.done ? "Reopen" : priorityName.map { "Mark done (\($0.lowercased()) priority)" } ?? "Mark done")

            VStack(alignment: .leading, spacing: 2) {
                Text(task.title)
                    .font(.system(size: 13))
                    .strikethrough(task.done)
                    .foregroundStyle(task.done ? .secondary : .primary)
                    .lineLimit(2)
                details
            }
            .frame(maxWidth: .infinity, alignment: .leading)

            rescheduleMenu
                .opacity(hovering || pickingDate || rowFocused || menuFocused ? 1 : 0)
        }
        // Done ↔ open: the check swaps, the title strikes through and greys, the priority mark
        // fades, together.
        .tkAnimation(MacTheme.Motion.fast, value: task.done)
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background {
            RowHighlight(hovering: hovering, focused: rowFocused)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(perform: openTask)
        // Keyboard: Tab reaches the row (with keyboard navigation on), Return opens it.
        .focusable(interactions: .activate)
        .focused($rowFocused)
        .focusEffectDisabled()
        .onKeyPress(.return) {
            openTask()
            return .handled
        }
        .help("Open \(task.key) in Taskeni")
        .contextMenu { contextMenu }
        .popover(isPresented: $pickingDate, arrowEdge: .trailing) { datePicker }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityValue(task.done ? "Done" : "")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the task in Taskeni")
        .accessibilityAction { openTask() }
        .accessibilityAction(named: task.done ? "Reopen" : "Mark done", toggleDone)
    }

    private func openTask() { open(model.webURL(for: task)) }

    private func toggleDone() { Task { await model.setDone(task, !task.done) } }

    /// Urgent and high are drawn as a coloured circle and a "!" / "!!" glyph; VoiceOver hears the name.
    private var priorityName: String? {
        switch task.priority {
        case "urgent": return "Urgent"
        case "high": return "High"
        default: return nil
        }
    }

    private var accessibilityText: String {
        var parts = [task.title]
        if let priorityName { parts.append("\(priorityName) priority") }
        parts.append(task.board)
        if showsDay, let due = task.dueDate { parts.append(DueDay.name(due, today: today)) }
        if let time = task.dueTime { parts.append(time) }
        if !task.labels.isEmpty { parts.append("Labels: " + task.labels.prefix(2).joined(separator: ", ")) }
        return parts.joined(separator: ", ")
    }

    private var details: some View {
        HStack(spacing: 4) {
            // A shape cue for priority, so it isn't colour alone (the quick-add syntax's ! and !!).
            if !task.done, let priorityGlyph {
                Image(systemName: priorityGlyph)
                    .font(.system(size: 10, weight: .bold))
                    .foregroundStyle(priorityTint)
            }
            BoardDot(hex: boardHex, id: task.boardId)
            Text(task.board).lineLimit(1)
            Text("·")
            Text(task.parent?.title ?? task.key).lineLimit(1)
            if showsDay, let due = task.dueDate {
                Text("·")
                Text(DueDay.name(due, today: today)).foregroundStyle(isOverdue ? .red : .secondary)
            }
            if let time = task.dueTime {
                Text("·")
                Text(time).monospacedDigit()
            }
            if !task.labels.isEmpty {
                Image(systemName: "tag").font(.system(size: 10))
                Text(task.labels.prefix(2).joined(separator: ", ")).lineLimit(1)
            }
        }
        .font(.caption)
        .foregroundStyle(.secondary)
    }

    private var priorityGlyph: String? {
        switch task.priority {
        case "urgent": return "exclamationmark.2"
        case "high": return "exclamationmark"
        default: return nil
        }
    }

    private var priorityTint: Color {
        switch task.priority {
        case "urgent": return .red
        case "high": return .orange
        default: return .secondary
        }
    }

    private var rescheduleMenu: some View {
        Menu {
            dueButtons
        } label: {
            Image(systemName: "calendar")
                .font(.system(size: 12))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .contentShape(Rectangle())
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .focused($menuFocused)
        .help("Change due date")
        .accessibilityLabel("Change due date")
    }

    @ViewBuilder private var dueButtons: some View {
        Button("Today") { move(today) }
            .disabled(task.dueDate == today)
        Button("Tomorrow") { move(DueDay.adding(1, to: today)) }
        Button("Next week (\(DueDay.short(DueDay.nextWeek(from: today))))") { move(DueDay.nextWeek(from: today)) }
        Button("Pick a date…") {
            picked = task.dueDate.flatMap(DueDay.date) ?? Date()
            pickingDate = true
        }
        if task.dueDate != nil {
            Divider()
            Button("Remove due date") { move(nil) }
        }
    }

    @ViewBuilder private var contextMenu: some View {
        Button("Open in Taskeni", action: openTask)
        Button(task.done ? "Reopen" : "Mark done", action: toggleDone)
        Divider()
        Menu("Due date") { dueButtons }
        Divider()
        Button("Copy key (\(task.key))") { copy(task.key) }
        Button("Copy link") { copy(model.webURL(for: task).absoluteString) }
    }

    private var datePicker: some View {
        VStack(alignment: .trailing, spacing: 12) {
            DatePicker("Due date", selection: $picked, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
            HStack {
                Button("Cancel") { pickingDate = false }
                    .keyboardShortcut(.cancelAction)
                Button("Set date") {
                    pickingDate = false
                    move(DueDay.string(picked))
                }
                .keyboardShortcut(.defaultAction)
            }
        }
        .padding(12)
    }

    private func move(_ day: String?) {
        Task { await model.reschedule(task, to: day) }
    }

    private func copy(_ s: String) {
        NSPasteboard.general.clearContents()
        NSPasteboard.general.setString(s, forType: .string)
    }
}

/// A notification: who, what, the task it's about; a click (or Return when focused) opens the
/// task (and marks it read).
struct MenuInboxRow: View {
    let item: NotificationItem
    let open: () -> Void
    @State private var hovering = false
    @FocusState private var focused: Bool

    private static let verb = ["comment": "commented", "mention": "mentioned you", "assigned": "assigned you", "nudge": "nudged you about this"]

    private var line: String {
        let n = item
        guard n.task != nil else { return (n.actor.map { $0.name + " " } ?? "") + n.text }
        if n.kind == "reminder" { return "Reminder for you" }
        if n.kind == "deadline" { return n.text.prefix(1).uppercased() + n.text.dropFirst() }
        return (n.actor?.name ?? "Someone") + " " + (Self.verb[n.kind] ?? n.text)
    }

    private var icon: String {
        switch item.kind {
        case "comment": return "text.bubble"
        case "mention": return "at"
        case "assigned": return "person.badge.plus"
        case "deadline": return "clock"
        case "reminder": return "alarm"
        case "nudge": return "bell"
        default: return "exclamationmark.triangle"
        }
    }

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            avatar
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(line)
                        .font(.system(size: 13, weight: item.read ? .regular : .semibold))
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Text(item.date, format: .relative(presentation: .named, unitsStyle: .abbreviated))
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                        .lineLimit(1)
                        .fixedSize()
                }
                if let t = item.task {
                    HStack(spacing: 4) {
                        BoardDot(hex: t.boardColorHex, id: t.boardId)
                        Text(t.title).lineLimit(1)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
                if let body = item.comment?.body, !body.isEmpty {
                    Text(body)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Circle()
                .fill(MacTheme.accentColor)
                .frame(width: 8, height: 8)
                .padding(.top, 4)
                .opacity(item.read ? 0 : 1)
                .accessibilityHidden(item.read)
                .accessibilityLabel("Unread")
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .opacity(item.read ? 0.8 : 1)
        .background {
            RowHighlight(hovering: hovering, focused: focused)
        }
        .contentShape(Rectangle())
        .onHover { hovering = $0 }
        .onTapGesture(perform: open)
        .focusable(interactions: .activate)
        .focused($focused)
        .focusEffectDisabled()
        .onKeyPress(.return) {
            open()
            return .handled
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isButton)
        .accessibilityAction { open() }
    }

    @ViewBuilder private var avatar: some View {
        if let a = item.actor {
            if let image = AvatarCache.image(a) {
                Image(nsImage: image).resizable().scaledToFill().frame(width: 24, height: 24).clipShape(Circle())
            } else {
                Text(a.initials)
                    .font(.system(size: 10, weight: .semibold))
                    .frame(width: 24, height: 24)
                    .background { Circle().fill(MacTheme.accentColor.opacity(0.25)) }
            }
        } else {
            Image(systemName: icon)
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .frame(width: 24, height: 24)
                .background { Circle().fill(Color.primary.opacity(0.06)) }
        }
    }
}

/// A row's hover fill, plus the keyboard focus ring in the row's own corner (4).
private struct RowHighlight: View {
    let hovering: Bool
    let focused: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: MacTheme.R.menuItem, style: .continuous)
        shape
            .fill(hovering || focused ? Color.primary.opacity(contrast == .increased ? 0.14 : 0.06) : .clear)
            .overlay {
                if focused { shape.strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2) }
            }
    }
}

/// Decoded profile pictures (data URLs), so rows don't decode them on every redraw.
@MainActor
private enum AvatarCache {
    private static var images: [String: NSImage] = [:]

    static func image(_ p: Person) -> NSImage? {
        guard let s = p.avatar, let comma = s.firstIndex(of: ","), s.hasPrefix("data:") else { return nil }
        let key = p.id + String(s.count)
        if let hit = images[key] { return hit }
        guard let data = Data(base64Encoded: String(s[s.index(after: comma)...])), let image = NSImage(data: data) else { return nil }
        images[key] = image
        return image
    }
}
