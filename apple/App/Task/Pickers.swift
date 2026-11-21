import SwiftUI
import TaskeniKit

// The task screen's pickers, drawn as the web's popovers inside the kit's sheets (.tkSheet): no
// system navigation bars, lists or date pickers. Each closes itself with \.tkDismiss.

/// Due or start date: quick picks and the month grid, an optional time for due dates, and Remove.
struct DueDateSheet: View {
    let today: String
    var showsTime = true
    var title = "Due date"
    let onSave: (String?, String?) -> Void
    @State private var date: String?
    @State private var time: String?

    init(due: String?, time: String?, today: String, showsTime: Bool = true, title: String = "Due date", onSave: @escaping (String?, String?) -> Void) {
        self.today = today
        self.showsTime = showsTime
        self.title = title
        self.onSave = onSave
        _date = State(initialValue: due)
        _time = State(initialValue: time)
    }

    /// One panel, as the web's (DueTimePanel): each pick saves at once and the sheet stays open, so a
    /// date and then a time take two taps; Clear removes both.
    var body: some View {
        DueTimePanel(today: today, value: date, time: time, shortcuts: showsTime, emptyLabel: "No " + title.lowercased(),
                     onSelect: { d in
                         date = d
                         onSave(d, showsTime ? time : nil)
                     },
                     onTime: showsTime ? { t in
                         time = t
                         // A time with no date yet lands on today, as the web.
                         if date == nil { date = today }
                         onSave(date, t)
                     } : nil,
                     onClear: {
                         date = nil
                         time = nil
                         onSave(nil, nil)
                     })
            .padding(.bottom, 8)
    }
}

/// Assignees: people who can see the board. Each tap adds or removes someone straight away.
struct PeoplePickerSheet: View {
    let people: [Person]
    /// Seeded once from the task when the sheet opens; each tap saves.
    @State private var selected: Set<String>
    let onSave: (Set<String>) -> Void
    @State private var query = ""

    init(people: [Person], selected: Set<String>, onSave: @escaping (Set<String>) -> Void) {
        self.people = people
        self.onSave = onSave
        _selected = State(initialValue: selected)
    }

    private var shown: [Person] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? people : people.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        VStack(spacing: 8) {
            TKSearchField(placeholder: "Search people", text: $query).padding(.horizontal, 16).padding(.top, 4)
            ScrollView {
                LazyVStack(spacing: 1) {
                    if people.isEmpty { TKSpinner().padding(24) }
                    ForEach(shown) { p in
                        let on = selected.contains(p.id)
                        Button {
                            Haptics.select()
                            if on { selected.remove(p.id) } else { selected.insert(p.id) }
                            onSave(selected)
                        } label: {
                            HStack(spacing: 8) {
                                Avatar(name: p.name, color: p.color, image: p.avatar, size: 28)
                                Text(p.name).font(TK.Font.body).foregroundStyle(TK.ink).lineLimit(1)
                                Spacer(minLength: 8)
                                if on { TKIcon("check", size: 16).foregroundStyle(TK.ink) }
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 48)
                            .background(on ? TK.subtle : .clear, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(TKRowPressStyle(radius: TK.R.md))
                        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                    }
                    if !people.isEmpty && shown.isEmpty { TKEmptyState(icon: "users", title: "No one matches") }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: 440)
        }
    }
}

/// Labels from the task's board, toggled straight away. Type a name at the bottom to make a new
/// label (ticked at once); Manage labels opens the board's list to rename, recolour or delete.
struct LabelPickerSheet: View {
    let labels: [LabelTag]
    var boardId: String? = nil
    /// Seeded once from the task when the sheet opens; each tap saves.
    @State private var selected: Set<String>
    var manage: (() -> Void)? = nil
    let onSave: (Set<String>) -> Void

    init(labels: [LabelTag], boardId: String? = nil, selected: Set<String>, manage: (() -> Void)? = nil, onSave: @escaping (Set<String>) -> Void) {
        self.labels = labels
        self.boardId = boardId
        self.manage = manage
        self.onSave = onSave
        _selected = State(initialValue: selected)
    }
    @State private var made: [LabelTag] = []
    @State private var newName = ""
    @State private var creating = false
    @State private var failed: String?
    @AppStorage("labelTipSeen") private var tipSeenRaw = ""
    @FocusState private var typing: Bool

    private var all: [LabelTag] { labels + made.filter { m in !labels.contains { $0.name == m.name } } }
    private var problem: String? { BoardAdmin.labelProblem(newName, others: all.map(\.name)) }

    var body: some View {
        ScrollView {
            VStack(spacing: 1) {
                // Once per board: what labels are for.
                if let boardId, !tipSeenRaw.split(separator: ",").contains(Substring(boardId)) {
                    HStack(alignment: .top, spacing: 8) {
                        TKIcon("info", size: 15).foregroundStyle(TK.ink2)
                        Text("Labels group tasks by type or theme, like Bug or Client A. Filters, rules and reports use them.")
                            .font(TK.Font.bodySm).foregroundStyle(TK.ink2)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer(minLength: 0)
                        Button { tipSeenRaw += (tipSeenRaw.isEmpty ? "" : ",") + boardId } label: {
                            TKIcon("x", size: 13).foregroundStyle(TK.ink3).frame(width: 28, height: 28).tkHitArea(8)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Dismiss tip")
                    }
                    .padding(12)
                    .background(TK.row, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                    .padding(.bottom, 8)
                }
                ForEach(all) { l in
                    let on = selected.contains(l.name)
                    Button {
                        Haptics.select()
                        if on { selected.remove(l.name) } else { selected.insert(l.name) }
                        onSave(selected)
                    } label: {
                        HStack(spacing: 12) {
                            TKCheckbox(on: on)
                            LabelChip(name: l.name, tone: l.tone)
                            Spacer()
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TKRowPressStyle(radius: TK.R.md))
                    .accessibilityLabel(l.name)
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                }
                if boardId != nil { newRow }
                if let manage {
                    Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.vertical, 8).padding(.horizontal, 12)
                    TKMenuRow(icon: "settings", title: "Manage labels", action: manage)
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .frame(maxHeight: 520)
    }

    /// A new label: type its name, Return or + makes it on the board and ticks it.
    private var newRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 12) {
                TKIcon("plus", size: 16).foregroundStyle(TK.ink2).frame(width: 22)
                TextField("", text: $newName, prompt: Text("New label").foregroundStyle(TK.placeholder))
                    .font(TK.Font.body).foregroundStyle(TK.ink)
                    .focused($typing)
                    .submitLabel(.done)
                    .onSubmit(create)
                if creating {
                    TKSpinner().foregroundStyle(TK.ink3)
                } else if !newName.trimmingCharacters(in: .whitespaces).isEmpty {
                    TKButton("Add", variant: .primary, size: .sm, action: create)
                        .fixedSize()
                        .disabled(problem != nil)
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            if let message = problem ?? failed {
                Text(message).font(TK.Font.meta).foregroundStyle(TK.danger).padding(.leading, 46)
            }
        }
    }

    private func create() {
        let name = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let boardId, !name.isEmpty, problem == nil, !creating else { return }
        creating = true
        failed = nil
        Task {
            defer { creating = false }
            let admin = BoardAdmin.shared
            if admin.board(boardId) == nil { await admin.load() }
            guard let board = admin.board(boardId) else { failed = "Couldn’t add it. Try again."; return }
            let label = BoardAdmin.Label(id: AccountStore.uid("lb"), name: name, tone: BoardAdmin.nextTone(after: board.labels.map(\.tone)))
            do {
                try await admin.setLabels(boardId, board.labels + [label])
                made.append(LabelTag(id: label.id, name: label.name, tone: label.tone))
                selected.insert(label.name)
                onSave(selected)
                newName = ""
                Haptics.success()
            } catch {
                failed = "Couldn’t add it. Try again."
            }
        }
    }
}

/// DS.EditableDescription on a phone: the text area, a Markdown hint, Cancel and Save.
struct DescriptionEditorSheet: View {
    /// A draft seeded once from the task's description.
    @State private var text: String
    private let original: String
    let onSave: (String) -> Void
    @Environment(\.tkDismiss) private var dismiss

    init(text: String, onSave: @escaping (String) -> Void) {
        original = text
        self.onSave = onSave
        _text = State(initialValue: text)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            TKTextArea(placeholder: "Add a description. What does done look like? Markdown works.", text: $text, minLines: 6)
            Text("Markdown works: **bold**, *italic*, lists, links.").font(TK.Font.meta).foregroundStyle(TK.ink3)
            // Save is the bar's confirm action; the close button asks before discarding typing.
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
        .tkSheetDirty(text != original)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                Button("Save") {
                    dismiss()
                    onSave(text)
                }
                .buttonStyle(.borderedProminent)
                .tint(TK.accent)
                .foregroundStyle(TK.onAccent)
                .disabled(text == original)
            }
        }
    }
}

/// "Log time" or "Estimate": one duration field with a line of help.
struct DurationSheet: View {
    let estimate: Bool
    @Binding var text: String
    let save: () -> Void
    @Environment(\.tkDismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(estimate ? "How long should this take? Leave it empty to clear the estimate." : "How long did you spend? For example 45m, 1h 30m or 2h.")
                .font(TK.Font.bodySm).foregroundStyle(TK.ink2)
                .fixedSize(horizontal: false, vertical: true)
            TextField("", text: $text, prompt: Text("1h 30m").foregroundStyle(TK.placeholder))
                .font(TK.Font.body)
                .foregroundStyle(TK.ink)
                .focused($focused)
                .autocorrectionDisabled()
                .noAutocapitalization()
                .submitLabel(.done)
                .onSubmit(done)
                .padding(.horizontal, 12)
                .frame(minHeight: 44)
                .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                .overlay { RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).strokeBorder(focused ? TK.focus : TK.border) }
            HStack(spacing: 8) {
                Spacer()
                TKButton("Cancel", variant: .subtle) { dismiss() }
                TKButton(estimate ? "Save estimate" : "Log time", variant: .primary, action: done)
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
        .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { focused = true } }
    }

    private func done() {
        dismiss()
        save()
    }
}
