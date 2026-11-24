import AppKit
import SwiftUI
import TaskeniKit

/// A task in the menu bar panel: the circle completes it, a click (or Return with keyboard focus)
/// opens it in Taskeni, the calendar button (on hover or focus) and the context menu move its due
/// date or copy it. Pick a Date… opens a calendar inside the row (a popover can't open another).
struct MenuTaskRow: View {
    let task: TaskSummary
    let model: MenuBarModel
    /// Show the due day in the details line (Overdue); Today and Upcoming group by day instead.
    var showsDay = false
    let close: () -> Void

    @State private var hovering = false
    @State private var pickingDate = false
    @State private var picked = Date()
    @FocusState private var rowFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce

    private var today: String { model.today }
    private var state: AppState { model.state }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                CompletionButton(done: task.done, title: task.title, size: 16) { state.toggleDone(task) }
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 4 }
                    .help(task.done ? "Mark as Not Done" : "Mark as Done")

                VStack(alignment: .leading, spacing: 2) {
                    Text(task.title)
                        .font(.body)
                        .strikethrough(task.done)
                        .foregroundStyle(task.done ? Palette.secondary : Palette.ink)
                        .lineLimit(2)
                    details
                }
                .frame(maxWidth: .infinity, alignment: .leading)

                rescheduleMenu
                    .opacity(hovering || rowFocused || pickingDate ? 1 : 0)
            }
            .padding(.horizontal, 8)
            .padding(.vertical, 5)
            .contentShape(Rectangle())
            .onTapGesture(perform: openTask)

            if pickingDate {
                datePicker
                    .transition(reduce ? .opacity : .move(edge: .top).combined(with: .opacity))
            }
        }
        .clipped()
        .motion(Motion.standard, value: pickingDate)
        .motion(Motion.snappy, value: task.done)
        .background { MenuRowHighlight(hovering: hovering, focused: rowFocused) }
        .onHover { hovering = $0 }
        .focusable(interactions: .activate)
        .focused($rowFocused)
        .focusEffectDisabled()
        .onKeyPress(.return) {
            openTask()
            return .handled
        }
        .help("Open \(task.key) in Taskeni")
        .contextMenu { contextMenu }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityValue(task.done ? String(localized: "Done") : "")
        .accessibilityAddTraits(.isButton)
        .accessibilityHint("Opens the task in Taskeni")
        .accessibilityIdentifier("menubar.task.\(task.key)")
        .accessibilityAction { openTask() }
        .accessibilityAction(named: task.done ? "Mark as Not Done" : "Mark as Done") { state.toggleDone(task) }
        .accessibilityAction(named: "Due Tomorrow") { move(MenuDueDay.adding(1, to: today)) }
    }

    private func openTask() {
        close()
        model.open(task.key)
    }

    private var accessibilityText: String {
        var parts = [task.title, task.board]
        if task.priority == "urgent" || task.priority == "high" { parts.append(String(localized: "\(Palette.priority(task.priority).label) priority")) }
        if showsDay, let due = task.dueDate { parts.append(MenuDueDay.name(due, today: today)) }
        if let time = task.dueTime { parts.append(time) }
        return parts.joined(separator: ", ")
    }

    private var details: some View {
        HStack(spacing: 5) {
            if !task.done, task.priority == "urgent" || task.priority == "high" {
                PriorityFlag(priority: task.priority)
            }
            BoardTile(id: task.boardId, icon: state.boards.first { $0.id == task.boardId }?.icon, color: state.boards.first { $0.id == task.boardId }?.colorHex, size: 12)
            Text(task.board).lineLimit(1)
            if showsDay || task.dueTime != nil {
                DueBadge(status: DueStatus(due: task.dueDate, time: task.dueTime, done: task.done, today: today), font: .subheadline)
            }
            if let label = task.labels.first {
                Text("#\(label)").lineLimit(1)
            }
        }
        .font(.subheadline)
        .foregroundStyle(Palette.secondary)
    }

    private var rescheduleMenu: some View {
        Menu {
            dueButtons
        } label: {
            Image(lucide: "calendar", size: 14)
        }
        .menuStyle(.button)
        .buttonStyle(.borderless)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Change Due Date")
        .accessibilityLabel("Change Due Date")
    }

    @ViewBuilder private var dueButtons: some View {
        Button("Today") { move(today) }
            .disabled(task.dueDate == today)
        Button("Tomorrow") { move(MenuDueDay.adding(1, to: today)) }
        Button("Next Week (\(MenuDueDay.short(MenuDueDay.nextWeek(from: today))))") { move(MenuDueDay.nextWeek(from: today)) }
        Button("Pick a Date…") {
            picked = task.dueDate.flatMap(MenuDueDay.date) ?? Date()
            pickingDate = true
        }
        if task.dueDate != nil {
            Divider()
            Button("Remove Due Date") { move(nil) }
        }
    }

    @ViewBuilder private var contextMenu: some View {
        Button("Open in Taskeni", action: openTask)
        Button(task.done ? "Mark as Not Done" : "Mark as Done") { state.toggleDone(task) }
        Divider()
        Menu("Due Date") { dueButtons }
        Divider()
        Button("Copy Key (\(task.key))") { Clipboard.copy(task.key) }
        Button("Copy Link") { Clipboard.copy(model.taskLink(task)) }
    }

    private var datePicker: some View {
        VStack(alignment: .trailing, spacing: 8) {
            DatePicker("Due Date", selection: $picked, displayedComponents: .date)
                .datePickerStyle(.graphical)
                .labelsHidden()
                .frame(maxWidth: .infinity)
            HStack {
                Button("Cancel") { pickingDate = false }
                    .keyboardShortcut(.cancelAction)
                Button("Set Date") {
                    pickingDate = false
                    move(MenuDueDay.string(picked))
                }
                .buttonStyle(.prominent)
                .keyboardShortcut(.defaultAction)
            }
            .controlSize(.small)
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 8)
    }

    private func move(_ day: String?) {
        state.reschedule(task, to: day)
    }
}

/// An update in the panel's Inbox: who, what, the task it's about; a click (or Return with focus)
/// marks it read and opens the task at the update.
struct MenuInboxRow: View {
    let item: NotificationItem
    let model: MenuBarModel
    let close: () -> Void
    @State private var hovering = false
    @FocusState private var focused: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            avatar
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(MenuBarModel.line(item))
                        .font(.body.weight(item.read ? .regular : .semibold))
                        .foregroundStyle(Palette.ink)
                        .lineLimit(2)
                    Spacer(minLength: 4)
                    Text(item.date, format: .relative(presentation: .named, unitsStyle: .abbreviated))
                        .font(.subheadline)
                        .foregroundStyle(Palette.tertiary)
                        .lineLimit(1)
                        .fixedSize()
                }
                if let t = item.task {
                    HStack(spacing: 5) {
                        BoardTile(id: t.boardId, icon: t.boardIcon, color: t.boardColorHex, size: 12)
                        Text(t.title).lineLimit(1)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
                }
                if let body = item.comment?.body, !body.isEmpty {
                    Text(body)
                        .font(.subheadline)
                        .foregroundStyle(Palette.secondary)
                        .lineLimit(2)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Circle()
                .fill(Palette.unread)
                .frame(width: 7, height: 7)
                .padding(.top, 5)
                .opacity(item.read ? 0 : 1)
                .accessibilityHidden(true)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 6)
        .background { MenuRowHighlight(hovering: hovering, focused: focused) }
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
        .contextMenu {
            Button("Open in Taskeni", action: open)
            Button(item.read ? "Mark as Unread" : "Mark as Read") {
                model.state.setInboxFlag(.read, ids: [item.id], value: !item.read)
            }
            if let t = item.task {
                Divider()
                Button("Copy Key (\(t.key))") { Clipboard.copy(t.key) }
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityValue(item.read ? "" : String(localized: "Unread"))
        .accessibilityAddTraits(.isButton)
        .accessibilityIdentifier("menubar.inbox.\(item.id)")
        .accessibilityAction { open() }
        .accessibilityAction(named: item.read ? "Mark as Unread" : "Mark as Read") {
            model.state.setInboxFlag(.read, ids: [item.id], value: !item.read)
        }
    }

    private func open() {
        close()
        model.open(item)
    }

    @ViewBuilder private var avatar: some View {
        if let a = item.actor {
            Avatar(name: a.name, color: a.color, image: a.avatar, size: 24)
        } else {
            Icon(Self.icon(item.kind), size: 12, relativeTo: .subheadline)
                .foregroundStyle(Palette.secondary)
                .frame(width: 24, height: 24)
                .background(Palette.raised, in: Circle())
        }
    }

    private static func icon(_ kind: String) -> String {
        switch kind {
        case "comment": "message-square"
        case "mention": "at-sign"
        case "assigned": "user-plus"
        case "deadline": "clock"
        case "reminder": "alarm-clock"
        default: "bell"
        }
    }
}

/// A row's hover fill and its keyboard focus ring, in the row's own corner.
struct MenuRowHighlight: View {
    let hovering: Bool
    let focused: Bool
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 6, style: .continuous)
        shape
            .fill(hovering || focused ? Palette.track.opacity(contrast == .increased ? 1.4 : 0.8) : .clear)
            .overlay {
                if focused { shape.strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2) }
            }
    }
}
