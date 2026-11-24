import SwiftUI
import TaskeniKit

/// A task as a card on the Board view: cover, labels, the name in Geist, then due date, priority,
/// checklist, subtasks, files, votes and the people on it. A selected card is tinted with an
/// accent border (grey while the window is in the background); the keyboard's card in a
/// multiple selection also gets the system focus ring.
struct BoardCard: View {
    let task: BoardTask
    let model: BoardModel
    var look = CardLook()
    @State private var hovering = false
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.appearsActive) private var appearsActive

    var body: some View {
        let store = model.store
        let labels = store.labels(task.labelIds)
        let people = store.people(task.assigneeIds)
        let votes = model.extras.votesOn ? model.extras.voteCount(task.id) : 0
        VStack(alignment: .leading, spacing: 7) {
            if let cover = task.coverUrl, let url = URL(string: cover) {
                AsyncImage(url: url) { image in
                    image.resizable().scaledToFill()
                } placeholder: {
                    Palette.raised
                }
                .frame(height: 84)
                .frame(maxWidth: .infinity)
                .clipShape(RoundedRectangle(cornerRadius: 6, style: .continuous))
                .accessibilityHidden(true)
            }
            if !labels.isEmpty {
                HStack(spacing: 4) {
                    ForEach(labels.prefix(3)) { LabelChip(name: $0.name, tone: $0.tone) }
                    if labels.count > 3 {
                        Text("+\(labels.count - 3)").font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                }
            }
            HStack(alignment: .firstTextBaseline, spacing: 6) {
                if task.done {
                    Icon("circle-check", size: 14, relativeTo: .body).foregroundStyle(Palette.success)
                }
                Text(task.title)
                    .font(.taskName)
                    .foregroundStyle(task.done ? Palette.tertiary : Palette.ink)
                    .strikethrough(task.done, color: Palette.tertiary)
                    .lineLimit(typeSize.isAccessibilitySize ? 8 : 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if hasMeta || votes > 0 || !people.isEmpty {
                HStack(spacing: 8) {
                    if task.dueDate != nil {
                        DueBadge(status: DueStatus(due: task.dueDate, time: task.dueTime, done: task.done, today: store.today), font: .subheadline)
                    }
                    if task.priority != "none" { PriorityFlag(priority: task.priority) }
                    if task.checklistTotal > 0 { ProgressTag(done: task.checklistDone, total: task.checklistTotal) }
                    if task.subtasksTotal > 0 { ProgressTag(done: task.subtasksDone, total: task.subtasksTotal, icon: "git-branch") }
                    if task.files > 0 {
                        HStack(spacing: 2) { Icon("paperclip", size: 12, relativeTo: .subheadline); Text("\(task.files)") }
                            .font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                    if votes > 0 {
                        HStack(spacing: 2) { Icon("thumbs-up", size: 12, relativeTo: .subheadline); Text("\(votes)").monospacedDigit() }
                            .font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                    Spacer(minLength: 0)
                    if !people.isEmpty { AvatarStack(names: people.map(\.name), size: 18, ring: Palette.card) }
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            // A card moved from a menu flashes, then fades back (Motion.highlightFade).
            shape.fill(look.flashed ? Palette.highlightFill : Palette.card)
        }
        .overlay {
            if look.selected { shape.fill((appearsActive ? Palette.accent : Palette.secondary).opacity(0.12)).allowsHitTesting(false) }
        }
        .overlay {
            shape.strokeBorder(border, lineWidth: look.selected ? 1.5 : 0.5)
        }
        .overlay {
            if look.ring && appearsActive {
                RoundedRectangle(cornerRadius: 11, style: .continuous)
                    .strokeBorder(Color(nsColor: .keyboardFocusIndicatorColor), lineWidth: 2.5)
                    .padding(-3.5)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: look.marker == .bottom ? .bottom : .top) {
            // Where a dragged card will land: a line in the gap above or below this card.
            ZStack {
                if let edge = look.marker {
                    Capsule()
                        .fill(Palette.highlight)
                        .frame(height: 3)
                        .offset(y: edge == .top ? -5.5 : 5.5)
                        .transition(.opacity)
                }
            }
            .motion(Motion.reduced, value: look.marker)
            .allowsHitTesting(false)
        }
        .shadow(color: .black.opacity(hovering ? 0.08 : 0.03), radius: hovering ? 4 : 1, y: 1)
        .contentShape(shape)
        .opacity(task.id.hasPrefix("pending-") ? 0.6 : (look.dimmed ? 0.4 : 1))
        .onHover { hovering = $0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(BoardTaskSpeech.label(task, model: model))
        .accessibilityAddTraits(look.selected ? .isSelected : [])
        .accessibilityHint(task.id.hasPrefix("pending-") ? String(localized: "Saving") : String(localized: "Shows the task in the panel"))
        .accessibilityIdentifier("board.card.\(task.key)")
    }

    private var shape: RoundedRectangle { RoundedRectangle(cornerRadius: 8, style: .continuous) }

    private var border: Color {
        if look.selected { return appearsActive ? Palette.accent : Palette.secondary.opacity(0.6) }
        return hovering ? Palette.separator.opacity(2) : Palette.separator
    }

    private var hasMeta: Bool {
        task.dueDate != nil || task.priority != "none" || task.checklistTotal > 0 || task.subtasksTotal > 0 || task.files > 0
    }
}

/// What VoiceOver reads for a task on any board view.
enum BoardTaskSpeech {
    @MainActor static func label(_ t: BoardTask, model: BoardModel) -> String {
        let store = model.store
        var parts = [t.title]
        if t.done { parts.append(String(localized: "done")) }
        if t.dueDate != nil { parts.append(DueStatus(due: t.dueDate, time: t.dueTime, done: t.done, today: store.today).spoken) }
        if t.priority != "none" { parts.append(String(localized: "\(Palette.priority(t.priority).label) priority")) }
        let names = store.people(t.assigneeIds).map(\.name)
        if !names.isEmpty { parts.append(names.joined(separator: ", ")) }
        let labels = store.labels(t.labelIds).map(\.name)
        if !labels.isEmpty { parts.append(labels.joined(separator: ", ")) }
        if t.checklistTotal > 0 { parts.append(String(localized: "checklist \(t.checklistDone) of \(t.checklistTotal)")) }
        if model.extras.votesOn, model.extras.voteCount(t.id) > 0 { parts.append(String(localized: "\(model.extras.voteCount(t.id)) votes")) }
        return parts.joined(separator: ", ")
    }
}

// MARK: - The task menu

/// Right-click on a task (or the whole selection when the task is part of it): the web's task menu.
struct BoardTaskMenu: View {
    let model: BoardModel
    let task: BoardTask
    @Environment(\.openWindow) private var openWindow

    /// The selection when this task is in it, else just this task.
    private var ids: [String] { model.selection.contains(task.id) && model.selection.count > 1 ? model.targets : [task.id] }

    var body: some View {
        let ids = ids
        let many = ids.count > 1
        let today = model.store.today
        let tasks = ids.compactMap(model.task)
        if !many {
            Button { model.openPage(task.id) } label: { Label("Open", lucide: "maximize-2") }
            Button { openWindow(id: "place", value: WindowPlace(task: model.ref(task))) } label: { Label("Open in New Window", lucide: "arrow-up-right") }
            Button {
                WindowTabs.host = NSApp.keyWindow
                openWindow(id: "place", value: WindowPlace(task: model.ref(task), asTab: true))
            } label: { Label("Open in New Tab", lucide: "arrow-up-right") }
            Divider()
        }
        let allDone = !tasks.isEmpty && tasks.allSatisfy(\.done)
        Button { model.setDone(ids, !allDone) } label: {
            Label(allDone ? (many ? "Mark \(ids.count) Tasks as Not Done" : "Mark as Not Done") : (many ? "Mark \(ids.count) Tasks as Done" : "Mark as Done"), lucide: allDone ? "rotate-ccw" : "circle-check")
        }
        if let me = model.me {
            let mine = !tasks.isEmpty && tasks.allSatisfy { $0.assigneeIds.contains(me) }
            Button { model.assignToMe(ids) } label: { Label(mine ? "Unassign Me" : "Assign to Me", lucide: "user") }
        }
        Menu {
            ForEach(model.people) { p in
                Toggle(p.name, isOn: Binding(get: { !tasks.isEmpty && tasks.allSatisfy { $0.assigneeIds.contains(p.id) } },
                                             set: { _ in model.toggleAssignee(ids, p.id) }))
            }
        } label: { Label("Assign", lucide: "users") }
        Menu {
            Button("Today") { model.setDue(ids, today) }
            Button("Tomorrow") { model.setDue(ids, DueText.add(1, to: today)) }
            Button("Next Week") { model.setDue(ids, DueText.nextWeek(from: today)) }
            Divider()
            Button("Remove Due Date") { model.setDue(ids, nil) }
        } label: { Label("Due", lucide: "calendar") }
        Menu {
            ForEach(Palette.priorities, id: \.self) { p in
                Toggle(Palette.priority(p).label, isOn: Binding(get: { !tasks.isEmpty && tasks.allSatisfy { $0.priority == p } }, set: { _ in model.setPriority(ids, p) }))
            }
        } label: { Label("Priority", lucide: "flag") }
        if !model.labels.isEmpty {
            Menu {
                ForEach(model.labels) { l in
                    Toggle(l.name, isOn: Binding(get: { !tasks.isEmpty && tasks.allSatisfy { $0.labelIds.contains(l.id) } }, set: { _ in model.toggleLabel(ids, l.id) }))
                }
            } label: { Label("Labels", lucide: "tag") }
        }
        Menu {
            ForEach(BoardSnooze.picks(today), id: \.date) { pick in
                Button(pick.label) { model.snooze(ids, until: pick.date) }
            }
        } label: { Label("Snooze", lucide: "alarm-clock") }
        Divider()
        Menu {
            ForEach(model.lists) { l in
                Toggle(l.name, isOn: Binding(get: { tasks.allSatisfy { $0.listId == l.id } }, set: { _ in model.move(ids, to: l.id, reveal: true) }))
            }
            Divider()
            if !many {
                Button("Move to Top") { model.move(ids, to: task.listId, index: 0, reveal: true) }
                Button("Move to Bottom") { model.move(ids, to: task.listId, index: nil, reveal: true) }
                Divider()
            }
            Button("Another Board…") { model.sheet = .moveToBoard(ids) }
        } label: { Label("Move To", lucide: "arrow-right") }
        Button { model.sheet = .alsoShow(ids) } label: { Label("Also Show On…", lucide: "layout-grid") }
        if !many {
            Button { model.duplicate(task.id) } label: { Label("Duplicate", lucide: "copy") }
        }
        Divider()
        Button { model.copyLink(ids) } label: { Label("Copy Link", lucide: "link") }
        Button { model.copyKey(ids) } label: { Label("Copy Key", lucide: "copy") }
        if !many {
            Button { model.copyBrief(task.id) } label: { Label("Copy as Brief", lucide: "file-text") }
            Button {
                if model.selection.isEmpty, let f = model.focused, f != task.id { model.selection.insert(f) }
                model.selection.insert(task.id)
            } label: { Label("Add to Selection", lucide: "square-check") }
        }
        Divider()
        Button { model.archive(ids) } label: { Label(many ? "Archive \(ids.count) Tasks" : "Archive", lucide: "archive") }
        Button(role: .destructive) { model.requestDelete(ids) } label: {
            Label(ids.count >= BoardModel.confirmDeleteAt ? "Move \(ids.count) Tasks to Trash…" : (many ? "Move \(ids.count) Tasks to Trash" : "Move to Trash"), lucide: "trash")
        }
    }
}

/// Snooze's quick picks (src/shared/snooze.ts): Tomorrow, Next Monday, Next month.
enum BoardSnooze {
    static func picks(_ today: String) -> [(label: String, date: String)] {
        let dow = Recurrence.weekday(today)
        let monday = DueText.add((8 - dow) % 7 == 0 ? 7 : (8 - dow) % 7, to: today)
        return [(String(localized: "Tomorrow"), DueText.add(1, to: today)), (String(localized: "Next Monday"), monday),
                (String(localized: "Next Month"), Recurrence.addMonthsClamped(today, 1))]
    }
}
