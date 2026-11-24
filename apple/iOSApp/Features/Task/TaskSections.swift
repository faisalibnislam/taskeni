import SwiftUI
import TaskeniKit

// The top half of the task page: the header, the properties, the description and checklists.

// MARK: - Header

/// Board › list (opens the board), the completion button and the title (edited in place, saved
/// on Return, when the field loses focus or when the page goes away), then who created it.
struct TaskHeaderSection: View {
    let model: TaskPageModel
    let detail: TaskDetail
    let boardLook: (icon: String?, color: String?)
    let openBoard: () -> Void
    @State private var title = ""
    @FocusState private var titleFocused: Bool
    @ScaledMetric(relativeTo: .title2) private var titleMiddle: CGFloat = 8

    var body: some View {
        Section {
            VStack(alignment: .leading, spacing: 8) {
                breadcrumb
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    CompletionButton(done: detail.done, title: detail.title, size: 26) { model.setDone(!detail.done) }
                        // The circle's middle on the middle of the title's first line.
                        .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + titleMiddle }
                        .padding(.leading, -10)
                        .disabled(!detail.canEdit)
                        .accessibilityIdentifier("task.check")
                    TextField("Title", text: $title, axis: .vertical)
                        .font(.taskTitle)
                        .foregroundStyle(Palette.ink)
                        .focused($titleFocused)
                        .submitLabel(.done)
                        .disabled(!detail.canEdit)
                        .accessibilityIdentifier("task.title")
                }
                if let by = detail.createdBy, !by.isEmpty {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Avatar(name: by, size: 20)
                            .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                        Text(createdLine(by))
                            .font(.footnote)
                            .foregroundStyle(Palette.secondary)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
            .padding(.vertical, 4)
        }
        .cellBackground()
        .onAppear { if title.isEmpty { title = detail.title } }
        .onChange(of: detail.title) { _, t in if !titleFocused { title = t } }
        .onChange(of: title) { _, t in
            // Return ends editing (a title is one paragraph).
            if t.contains("\n") {
                title = t.replacingOccurrences(of: "\n", with: "")
                titleFocused = false
            }
        }
        .onChange(of: titleFocused) { _, focused in
            if !focused { title = model.saveTitle(title) }
        }
        .onDisappear { model.saveTitle(title) }
    }

    private var breadcrumb: some View {
        Button(action: openBoard) {
            // One line when it fits; at large sizes the list goes under the board.
            ViewThatFits(in: .horizontal) {
                HStack(spacing: 6) {
                    tile
                    Text(detail.board).lineLimit(1)
                    chevron
                    Text(listName).lineLimit(1)
                }
                VStack(alignment: .leading, spacing: 2) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        tile.alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 5 }
                        Text(detail.board)
                    }
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        chevron
                        Text(listName)
                    }
                }
            }
            .font(.footnote)
            .foregroundStyle(Palette.secondary)
            .frame(minHeight: 32)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text("\(detail.board), \(detail.list)"))
        .accessibilityHint(Text("Opens the board"))
    }

    private var listName: String { detail.list.isEmpty ? String(localized: "List") : detail.list }

    private var tile: some View {
        BoardTile(id: detail.boardId, icon: boardLook.icon, color: boardLook.color, size: 18)
    }

    private var chevron: some View {
        Icon("chevron-right", size: 12, relativeTo: .footnote)
            .foregroundStyle(Palette.tertiary)
            .flipsForRightToLeftLayoutDirection(true)
    }

    private func createdLine(_ by: String) -> String {
        guard let ms = detail.createdAt else { return String(localized: "Created by \(by)") }
        let date = Date(ms: ms).formatted(.dateTime.month(.abbreviated).day().year())
        return String(localized: "\(by) created this on \(date)")
    }
}

// MARK: - Properties

/// List, people, dates, priority, labels and estimate: each row opens a system menu or picker.
struct TaskPropertiesSection<PickerContent: View>: View {
    let model: TaskPageModel
    let detail: TaskDetail
    let board: BoardDetail?
    let today: String
    let flash: String?
    /// The open picker: shown from its row (a popover on iPad, a sheet on iPhone).
    @Binding var sheet: TaskSheet?
    @ViewBuilder let picker: (TaskSheet) -> PickerContent
    let newLabel: () -> Void
    let manageLabels: () -> Void

    var body: some View {
        Section {
            listRow
            TaskPropertyRow(title: String(localized: "Assignees"), icon: "users", id: "assignees", flash: flash == "tf-assignees", enabled: detail.canEdit) {
                sheet = .assignees
            } value: {
                if detail.assignees.isEmpty {
                    TaskPlaceholder(String(localized: "Add People"))
                } else {
                    HStack(spacing: 8) {
                        AvatarStack(names: detail.assignees, size: 24)
                        Text(detail.assignees.count == 1 ? detail.assignees[0] : String(localized: "\(detail.assignees.count) people"))
                            .foregroundStyle(Palette.secondary)
                            .lineLimit(1)
                    }
                }
            }
            .modifier(TaskPickerAnchor(kind: .assignees, sheet: $sheet, picker: picker))
            .id("tf-assignees")
            TaskPropertyRow(title: String(localized: "Due Date"), icon: "calendar", id: "due date", flash: flash == "tf-due", enabled: detail.canEdit) {
                sheet = .due
            } value: {
                if detail.dueDate != nil {
                    let status = DueStatus(due: detail.dueDate, time: detail.dueTime, done: detail.done, today: today)
                    Text(status.text).foregroundStyle(status.kind == .overdue || status.kind == .today ? status.color : Palette.secondary)
                        .accessibilityLabel(status.spoken)
                } else {
                    TaskPlaceholder(String(localized: "Add a Date"))
                }
            }
            .modifier(TaskPickerAnchor(kind: .due, sheet: $sheet, picker: picker))
            .id("tf-due")
            TaskPropertyRow(title: String(localized: "Start Date"), icon: "calendar-days", id: "start date", enabled: detail.canEdit) {
                sheet = .start
            } value: {
                if let s = detail.startDate {
                    Text(DueText.label(s, today: today)).foregroundStyle(Palette.secondary)
                } else {
                    TaskPlaceholder(String(localized: "Add a Date"))
                }
            }
            .modifier(TaskPickerAnchor(kind: .start, sheet: $sheet, picker: picker))
            priorityRow
            TaskPropertyRow(title: String(localized: "Labels"), icon: "tag", id: "labels", enabled: detail.canEdit) {
                sheet = .labels
            } value: {
                if detail.labels.isEmpty {
                    TaskPlaceholder(String(localized: "Add Labels"))
                } else {
                    TaskFlow(spacing: 4) {
                        ForEach(labelTags, id: \.name) { LabelChip(name: $0.name, tone: $0.tone) }
                    }
                }
            }
            .modifier(TaskPickerAnchor(kind: .labels, sheet: $sheet, picker: picker))
            .contextMenu {
                if detail.canEdit {
                    Button(action: newLabel) { Label("New Label…", lucide: "plus") }
                    Button(action: manageLabels) { Label("Manage Labels", lucide: "settings") }
                }
            }
            .accessibilityAction(named: Text("New Label")) { if detail.canEdit { newLabel() } }
            .accessibilityAction(named: Text("Manage Labels")) { if detail.canEdit { manageLabels() } }
            TaskPropertyRow(title: String(localized: "Estimate"), icon: "clock", id: "estimate", enabled: detail.canEdit) {
                sheet = .estimate
            } value: {
                if let e = detail.estimateMinutes {
                    Text(TimerStore.format(e.rounded().safeInt ?? 0)).monospacedDigit().foregroundStyle(Palette.secondary)
                } else {
                    TaskPlaceholder(String(localized: "None"))
                }
            }
            .modifier(TaskPickerAnchor(kind: .estimate, sheet: $sheet, picker: picker))
        } header: {
            Text("Details")
        }
        .cellBackground()
    }

    private var labelTags: [LabelTag] {
        detail.labels.map { n in detail.labelTags.first { $0.name == n } ?? board?.labels.first { $0.name == n } ?? LabelTag(id: n, name: n, tone: "gray") }
    }

    /// The list, as a menu of the board's lists (moving the task). Plain until the board loads.
    @ViewBuilder private var listRow: some View {
        if let board, !board.lists.isEmpty {
            Picker(selection: Binding(get: { detail.listId }, set: { id in
                if let l = board.lists.first(where: { $0.id == id }) { model.move(to: l) }
            })) {
                ForEach(board.lists) { l in
                    if l.id == board.completionListId {
                        Label { Text(l.name) } icon: { Image(lucide: "circle-check") }.tag(l.id)
                    } else {
                        Text(l.name).tag(l.id)
                    }
                }
            } label: {
                TaskLabel("List", icon: "columns-3")
            }
            .pickerStyle(.menu)
            .tint(Palette.secondary)
            .disabled(!detail.canEdit)
            .accessibilityIdentifier("property.list")
        } else {
            LabeledContent {
                Text(detail.list).foregroundStyle(Palette.secondary)
            } label: {
                TaskLabel("List", icon: "columns-3")
            }
            .accessibilityIdentifier("property.list")
        }
    }

    private var priorityRow: some View {
        Picker(selection: Binding(get: { Palette.priorities.contains(detail.priority) ? detail.priority : "none" }, set: { model.setPriority($0) })) {
            ForEach(Palette.priorities, id: \.self) { p in
                Label(Palette.priority(p).label, lucide: Palette.priority(p).icon).tag(p)
            }
        } label: {
            TaskLabel("Priority", icon: "flag")
        }
        .pickerStyle(.menu)
        .tint(detail.priority == "none" ? Palette.secondary : Palette.priority(detail.priority).ink)
        .disabled(!detail.canEdit)
        .accessibilityIdentifier("property.priority")
    }
}

/// Shows a property's picker from its row while `sheet` is that picker.
private struct TaskPickerAnchor<PickerContent: View>: ViewModifier {
    let kind: TaskSheet
    @Binding var sheet: TaskSheet?
    let picker: (TaskSheet) -> PickerContent

    func body(content: Content) -> some View {
        content.pickerPopover(isPresented: Binding(get: { sheet?.id == kind.id },
                                                   set: { if !$0, sheet?.id == kind.id { sheet = nil } }),
                              size: kind.popoverSize) { picker(kind) }
    }
}

/// A property: its icon and name, then its value; tap to change it. At accessibility sizes the
/// value goes under the name.
struct TaskPropertyRow<Value: View>: View {
    let title: String
    let icon: String
    let id: String
    var flash = false
    var enabled = true
    let action: () -> Void
    @ViewBuilder var value: Value
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        Button(action: action) {
            Group {
                if typeSize.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 6) {
                        name
                        value.frame(maxWidth: .infinity, alignment: .leading)
                    }
                } else {
                    HStack(spacing: 12) {
                        name.layoutPriority(1)
                        Spacer(minLength: 8)
                        value.frame(alignment: .trailing)
                    }
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
        .listRowBackground(flash ? Palette.highlightFill : Palette.surface)
        .accessibilityElement(children: .combine)
        .accessibilityHint(enabled ? Text("Double-tap to change") : Text(""))
        .accessibilityIdentifier("property.\(id)")
    }

    private var name: some View {
        TaskLabel(verbatim: title, icon: icon).foregroundStyle(Palette.ink)
    }
}

/// A missing value ("Add a Date").
struct TaskPlaceholder: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View { Text(text).foregroundStyle(Palette.placeholder) }
}

// MARK: - Description

/// The description in Markdown, or an invitation to write one. Edit opens the editor.
struct TaskDescriptionSection: View {
    let detail: TaskDetail
    let edit: () -> Void

    var body: some View {
        let empty = detail.description.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
        if !empty || detail.canEdit {
            Section {
                if empty {
                    Button(action: edit) {
                        VStack(alignment: .leading, spacing: 4) {
                            TaskLabel("Add a Description", icon: "pencil")
                                .foregroundStyle(Palette.accent)
                            Text("What does done look like? Markdown works.")
                                .font(.footnote)
                                .foregroundStyle(Palette.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityIdentifier("task.description.add")
                } else {
                    MarkdownText(detail.description)
                        .padding(.vertical, 4)
                        .accessibilityIdentifier("task.description")
                }
            } header: {
                HStack {
                    Text("Description")
                    Spacer()
                    if !empty && detail.canEdit {
                        Button("Edit", action: edit)
                            .font(.subheadline)
                            .textCase(nil)
                            .frame(minWidth: Metrics.touch, minHeight: Metrics.touch, alignment: .trailing)
                            .accessibilityLabel("Edit Description")
                            .accessibilityIdentifier("task.description.edit")
                    }
                }
            }
            .cellBackground()
        }
    }
}

// MARK: - Checklists

/// One checklist: progress, items to tick (press and hold or swipe to rename or delete), and a
/// field that adds items (Return adds and keeps typing). `checklist` nil: none yet.
struct TaskChecklistSection: View {
    let model: TaskPageModel
    let checklist: TaskDetail.Checklist?
    let canEdit: Bool
    let rename: (TaskDetail.Checklist.Item) -> Void
    /// Deletes an item (after the row asks).
    let delete: (TaskDetail.Checklist.Item) -> Void
    @State private var newItem = ""
    @State private var deleting: TaskDetail.Checklist.Item?
    @FocusState private var adding: Bool

    var body: some View {
        let items = checklist?.items ?? []
        let done = items.count(where: \.done)
        Section {
            ForEach(items) { item in
                row(item)
            }
            if canEdit {
                HStack(spacing: 12) {
                    Icon("plus", size: 20, relativeTo: .body).foregroundStyle(Palette.secondary)
                        .accessibilityHidden(true)
                    TextField("Add an Item", text: $newItem)
                        .focused($adding)
                        .submitLabel(.return)
                        .onSubmit {
                            let text = newItem
                            newItem = ""
                            model.addItem(text, to: checklist?.id)
                            // Keep typing the next one.
                            if !text.trimmingCharacters(in: .whitespaces).isEmpty { adding = true }
                        }
                        .accessibilityIdentifier("task.checklist.add")
                }
            }
        } header: {
            HStack {
                Text(checklist?.title ?? String(localized: "Checklist"))
                Spacer()
                if !items.isEmpty {
                    Text("\(done) of \(items.count)")
                        .monospacedDigit()
                        .accessibilityLabel(Text("\(done) of \(items.count) done"))
                }
            }
        }
        .cellBackground()
    }

    private func row(_ item: TaskDetail.Checklist.Item) -> some View {
        Button { model.toggle(item) } label: {
            HStack(alignment: .firstTextBaseline, spacing: 12) {
                Icon(item.done ? "square-check" : "square", size: 22)
                    .foregroundStyle(item.done ? Palette.success : Palette.tertiary)
                    .alignmentGuide(.firstTextBaseline) { $0[VerticalAlignment.center] + 6 }
                Text(item.text)
                    .foregroundStyle(item.done ? Palette.secondary : Palette.ink)
                    .strikethrough(item.done, color: Palette.tertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .contentShape(Rectangle())
            .motion(Motion.snappy, value: item.done)
        }
        .buttonStyle(.plain)
        .disabled(!canEdit)
        .sensoryFeedback(.selection, trigger: item.done)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(item.text)
        .accessibilityValue(item.done ? Text("Done") : Text("Not done"))
        .accessibilityAddTraits(.isToggle)
        .accessibilityIdentifier("task.checklist.item")
        .swipeActions(edge: .trailing, allowsFullSwipe: false) {
            if canEdit {
                Button { deleting = item } label: { Label("Delete", lucide: "trash") }
                    .tint(Palette.swipeDestructive)
                Button { rename(item) } label: { Label("Rename", lucide: "pencil") }
                    .tint(Palette.swipeInfo)
            }
        }
        .contextMenu {
            if canEdit {
                Button { model.toggle(item) } label: {
                    if item.done { Label("Mark as Not Done", lucide: "square") } else { Label("Mark as Done", lucide: "square-check") }
                }
                Button { rename(item) } label: { Label("Rename", lucide: "pencil") }
                Button(role: .destructive) { deleting = item } label: { Label("Delete", lucide: "trash") }
            }
        }
        .confirmation(String(localized: "Delete this checklist item?"), for: item, pending: $deleting) { i in
            Button("Delete Item", role: .destructive) { delete(i) }
        } message: { _ in
            Text("This can't be undone.")
        }
        .accessibilityAction(named: Text("Rename")) { if canEdit { rename(item) } }
        .accessibilityAction(named: Text("Delete")) { if canEdit { deleting = item } }
    }
}

// MARK: - Flow

/// Chips that wrap onto more lines when they don't fit (labels), trailing-aligned on a row.
struct TaskFlow: Layout {
    var spacing: CGFloat = 4

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let rows = arrange(width: proposal.width ?? .infinity, subviews: subviews)
        let width = rows.map(\.width).max() ?? 0
        let height = rows.map(\.height).reduce(0, +) + spacing * CGFloat(max(rows.count - 1, 0))
        return CGSize(width: min(width, proposal.width ?? width), height: height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var y = bounds.minY
        for row in arrange(width: bounds.width, subviews: subviews) {
            var x = bounds.maxX - row.width
            for i in row.items {
                let size = subviews[i].sizeThatFits(.unspecified)
                subviews[i].place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(size))
                x += size.width + spacing
            }
            y += row.height + spacing
        }
    }

    private struct Row { var items: [Int] = []; var width: CGFloat = 0; var height: CGFloat = 0 }

    private func arrange(width: CGFloat, subviews: Subviews) -> [Row] {
        var rows: [Row] = [Row()]
        for i in subviews.indices {
            let size = subviews[i].sizeThatFits(.unspecified)
            let extra = rows[rows.count - 1].items.isEmpty ? size.width : size.width + spacing
            if rows[rows.count - 1].width + extra > width, !rows[rows.count - 1].items.isEmpty {
                rows.append(Row())
            }
            let r = rows.count - 1
            rows[r].width += rows[r].items.isEmpty ? size.width : size.width + spacing
            rows[r].height = max(rows[r].height, size.height)
            rows[r].items.append(i)
        }
        return rows.filter { !$0.items.isEmpty }
    }
}

/// A row's label: its name and a Lucide icon that grows with Dynamic Type (secondary ink).
struct TaskLabel: View {
    let title: Text
    let icon: String

    init(_ title: LocalizedStringKey, icon: String) {
        self.title = Text(title)
        self.icon = icon
    }

    init(verbatim title: String, icon: String) {
        self.title = Text(verbatim: title)
        self.icon = icon
    }

    var body: some View {
        Label {
            title
        } icon: {
            Icon(icon, size: 20, relativeTo: .body).foregroundStyle(Palette.secondary)
        }
    }
}
