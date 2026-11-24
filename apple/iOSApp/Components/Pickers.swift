import SwiftUI
import TaskeniKit

// Pickers shared by the task page, Quick add and board filters. System lists, search, date
// pickers and sheets; each one returns its result through a closure when Done is tapped (or at
// once for single choices).

// MARK: - Segmented choices

/// A page's scope (Active or Archived, a period, a section, a board's view), for `pageScopeBar`:
/// a segmented control at the bar's large size, or a menu when the segments don't fit (the largest
/// accessibility text sizes, long translations).
struct ScopePicker<Value: Hashable, Options: View>: View {
    let title: LocalizedStringKey
    @Binding var selection: Value
    @ViewBuilder var options: Options

    init(_ title: LocalizedStringKey, selection: Binding<Value>, @ViewBuilder options: () -> Options) {
        self.title = title
        _selection = selection
        self.options = options()
    }

    var body: some View {
        SegmentedOrMenu(title: title, selection: $selection, options: options)
    }
}

/// A choice inside a card (Home's Your Tasks, Team's Blocked and in Review): a segmented control
/// at the regular size across the card's full width, or a menu when the segments don't fit. Put
/// it in a stack with 12pt spacing (the card's own rhythm) so it has 12pt above and below.
struct CardSegmentedPicker<Value: Hashable, Options: View>: View {
    let title: LocalizedStringKey
    @Binding var selection: Value
    @ViewBuilder var options: Options

    init(_ title: LocalizedStringKey, selection: Binding<Value>, @ViewBuilder options: () -> Options) {
        self.title = title
        _selection = selection
        self.options = options()
    }

    var body: some View {
        SegmentedOrMenu(title: title, selection: $selection, options: options)
            .controlSize(.regular)
    }
}

/// Segmented across the width offered when the segments fit at their natural widths; else (and
/// always at accessibility sizes) a bordered capsule menu at the leading edge.
private struct SegmentedOrMenu<Value: Hashable, Options: View>: View {
    let title: LocalizedStringKey
    @Binding var selection: Value
    let options: Options
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Group {
            if type.isAccessibilitySize {
                menu
            } else {
                ViewThatFits(in: .horizontal) {
                    Picker(title, selection: $selection) { options }
                        .pickerStyle(.segmented)
                        .frame(maxWidth: .infinity)
                    menu
                }
            }
        }
        .labelsHidden()
    }

    private var menu: some View {
        Picker(title, selection: $selection) { options }
            .pickerStyle(.menu)
            .buttonStyle(.bordered)
            .buttonBorderShape(.capsule)
            .fixedSize()
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A sort or group-by choice inside a card: the current choice and a chevron as plain text at the
/// card's text edge (no inset), opening a menu of the choices.
struct CardMenuPicker<Value: Hashable>: View {
    let title: LocalizedStringKey
    @Binding var selection: Value
    let choices: [(value: Value, label: String)]

    init(_ title: LocalizedStringKey, selection: Binding<Value>, choices: [(value: Value, label: String)]) {
        self.title = title
        _selection = selection
        self.choices = choices
    }

    var body: some View {
        let current = choices.first { $0.value == selection }?.label ?? ""
        Menu {
            Picker(title, selection: $selection) {
                ForEach(choices, id: \.value) { Text($0.label).tag($0.value) }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 4) {
                Text(current)
                Icon("chevron-down", size: 14, relativeTo: .subheadline)
            }
            .font(.subheadline)
            .frame(minHeight: Metrics.touch)
            .contentShape(Rectangle())
        }
        .buttonStyle(.borderless)
        .accessibilityLabel(Text(title))
        .accessibilityValue(current)
    }
}

/// A filter as a bordered capsule showing its current choice (Reports' board, assignee and label),
/// opening a menu of the choices. Unlike a menu-style `Picker`, it takes the control size, so a
/// row of these matches a large scope control beside them.
struct FilterMenuPicker<Value: Hashable>: View {
    let title: LocalizedStringKey
    @Binding var selection: Value
    let choices: [(value: Value, label: String)]

    init(_ title: LocalizedStringKey, selection: Binding<Value>, choices: [(value: Value, label: String)]) {
        self.title = title
        _selection = selection
        self.choices = choices
    }

    var body: some View {
        let current = choices.first { $0.value == selection }?.label ?? ""
        Menu {
            Picker(title, selection: $selection) {
                ForEach(choices, id: \.value) { Text($0.label).tag($0.value) }
            }
            .pickerStyle(.inline)
        } label: {
            HStack(spacing: 6) {
                Text(current).lineLimit(1)
                Image(systemName: "chevron.up.chevron.down").imageScale(.small)
            }
        }
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .accessibilityLabel(Text(title))
        .accessibilityValue(current)
    }
}

// MARK: - Sheets

/// People to pick, one or several, searchable. Presented in a sheet (it brings its own
/// navigation bar with Cancel and Done).
struct PeoplePickerSheet: View {
    let title: String
    let people: [TKPickPerson]
    @State private var selected: Set<String>
    var multiple = true
    let done: (Set<String>) -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    init(title: String = String(localized: "Assignees"), people: [TKPickPerson], selected: Set<String>, multiple: Bool = true, done: @escaping (Set<String>) -> Void) {
        self.title = title
        self.people = people
        _selected = State(initialValue: selected)
        self.multiple = multiple
        self.done = done
    }

    private var shown: [TKPickPerson] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? people : people.filter { $0.name.lowercased().contains(q) || ($0.detail?.lowercased().contains(q) ?? false) }
    }

    var body: some View {
        NavigationStack {
            List {
                ForEach(shown) { p in
                    Button {
                        Haptics.select()
                        if multiple {
                            if selected.contains(p.id) { selected.remove(p.id) } else { selected.insert(p.id) }
                        } else {
                            done([p.id])
                            dismiss()
                        }
                    } label: {
                        HStack(spacing: 12) {
                            Avatar(name: p.name, color: p.color, image: p.avatar, size: 32)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).foregroundStyle(Palette.ink)
                                if let d = p.detail, !d.isEmpty { Text(d).font(.footnote).foregroundStyle(Palette.secondary) }
                            }
                            Spacer()
                            if selected.contains(p.id) {
                                Image(lucide: "check", size: 20, weight: 2.25).foregroundStyle(Palette.accent)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .accessibilityAddTraits(selected.contains(p.id) ? .isSelected : [])
                }
            }
            .overlay {
                if shown.isEmpty { EmptyState(String(localized: "No one found"), icon: "users") }
            }
            .groupedSheet()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search people"))
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                if multiple {
                    ToolbarItem(placement: .confirmationAction) {
                        Button(role: .confirm) { done(selected); dismiss() }
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// A label to pick: id, name and tone.
struct PickLabel: Identifiable, Hashable {
    let id: String
    let name: String
    var tone: String? = nil
}

/// Labels to pick, several, searchable.
struct LabelPickerSheet: View {
    let labels: [PickLabel]
    @State private var selected: Set<String>
    let done: (Set<String>) -> Void
    @State private var query = ""
    @Environment(\.dismiss) private var dismiss

    init(labels: [PickLabel], selected: Set<String>, done: @escaping (Set<String>) -> Void) {
        self.labels = labels
        _selected = State(initialValue: selected)
        self.done = done
    }

    private var shown: [PickLabel] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? labels : labels.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            List(shown) { l in
                Button {
                    Haptics.select()
                    if selected.contains(l.id) { selected.remove(l.id) } else { selected.insert(l.id) }
                } label: {
                    HStack {
                        LabelChip(name: l.name, tone: l.tone)
                        Spacer()
                        if selected.contains(l.id) {
                            Image(lucide: "check", size: 20, weight: 2.25).foregroundStyle(Palette.accent)
                        }
                    }
                    .contentShape(Rectangle())
                }
                .accessibilityLabel(l.name)
                .accessibilityAddTraits(selected.contains(l.id) ? .isSelected : [])
            }
            .overlay {
                if labels.isEmpty {
                    EmptyState(String(localized: "No labels yet"), icon: "tag", message: String(localized: "Add labels in the board's settings."))
                } else if shown.isEmpty {
                    EmptyState(String(localized: "No labels found"), icon: "tag")
                }
            }
            .groupedSheet()
            .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: Text("Search labels"))
            .navigationTitle("Labels")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) { done(selected); dismiss() } }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

/// A due (or start) date, with an optional time: quick choices, then the calendar.
/// Returns "yyyy-MM-dd" and "HH:mm" (nil for none).
struct DatePickerSheet: View {
    let title: String
    let today: String
    var allowsTime = true
    /// The remove button's name ("Remove Due Date", "Remove Start Date").
    var removeTitle = String(localized: "Remove Due Date")
    let done: (_ day: String?, _ time: String?) -> Void
    @State private var date: Date
    @State private var hasTime: Bool
    @State private var time: Date
    private let hadDate: Bool
    @Environment(\.dismiss) private var dismiss

    init(title: String = String(localized: "Due Date"), day: String?, time: String? = nil, today: String, allowsTime: Bool = true,
         removeTitle: String = String(localized: "Remove Due Date"), done: @escaping (String?, String?) -> Void) {
        self.title = title
        self.removeTitle = removeTitle
        self.today = today
        self.allowsTime = allowsTime
        self.done = done
        hadDate = day != nil
        let base = DueText.pickerDate(day) ?? DueText.pickerDate(today) ?? .now
        _date = State(initialValue: base)
        _hasTime = State(initialValue: time != nil)
        var c = DateComponents()
        if let time, time.count == 5 { c.hour = Int(time.prefix(2)); c.minute = Int(time.suffix(2)) } else { c.hour = 9; c.minute = 0 }
        _time = State(initialValue: Calendar.current.date(from: c) ?? .now)
    }

    private func finish(_ day: String?) {
        let hhmm: String? = hasTime && day != nil ? {
            let c = Calendar.current.dateComponents([.hour, .minute], from: time)
            return String(format: "%02d:%02d", c.hour ?? 9, c.minute ?? 0)
        }() : nil
        done(day, hhmm)
        dismiss()
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    quick("Today", icon: "sun", day: today)
                    quick("Tomorrow", icon: "calendar", day: DueText.add(1, to: today))
                    quick("Next Week", icon: "calendar-days", day: DueText.nextWeek(from: today))
                    if hadDate {
                        Button(role: .destructive) { finish(nil) } label: { Label(removeTitle, lucide: "x") }
                    }
                }
                .cellBackground()
                Section {
                    DatePicker(title, selection: $date, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                    if allowsTime {
                        Toggle("Time", isOn: $hasTime.motion()).toggleStyle(TaskeniSwitchStyle())
                        if hasTime {
                            DatePicker("Time", selection: $time, displayedComponents: .hourAndMinute)
                        }
                    }
                }
                .cellBackground()
            }
            .groupedPage()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) { Button(role: .confirm) { finish(DueText.day(fromPicker: date)) } }
            }
        }
        .presentationDetents([.large])
    }

    private func quick(_ label: LocalizedStringKey, icon: String, day: String) -> some View {
        Button { finish(day) } label: {
            HStack {
                Label(label, lucide: icon).foregroundStyle(Palette.ink)
                Spacer()
                Text(DueText.label(day, today: today) == DueText.short(day) ? DueText.short(day) : DueText.short(day))
                    .foregroundStyle(Palette.secondary)
            }
        }
    }
}

/// A board to pick, as a menu (Quick add, Move to board).
struct BoardMenu<LabelView: View>: View {
    let boards: [Board]
    let selected: String?
    let pick: (Board) -> Void
    @ViewBuilder var label: LabelView

    var body: some View {
        Menu {
            ForEach(boards) { b in
                Button {
                    pick(b)
                } label: {
                    if b.id == selected {
                        Label(b.name, lucide: "check")
                    } else {
                        Label(b.name, lucide: Lucide.icon(b.icon ?? "") != nil ? (b.icon ?? "columns-3") : "columns-3")
                    }
                }
            }
        } label: {
            label
        }
    }
}

// MARK: - Presenting pickers

extension View {
    /// A small picker for this control: a popover pointing at it where there's room (iPad), a sheet
    /// with the picker's own detents in compact width (iPhone) (HIG: popovers). `size` is the
    /// popover's ideal size; the sheet ignores it.
    func pickerPopover<Content: View>(isPresented: Binding<Bool>, size: CGSize = CGSize(width: 400, height: 560),
                                      @ViewBuilder content: @escaping () -> Content) -> some View {
        popover(isPresented: isPresented) {
            content().frame(idealWidth: size.width, idealHeight: size.height)
        }
    }
}

/// A name to type (a new list, a new label, a chat's title, a task on a day): one field in a
/// small sheet with Cancel and the action in its bar. Text-field alerts aren't used: alerts are
/// for confirmations and errors (HIG: alerts).
struct NameSheet: View {
    let title: String
    let field: String
    let action: String
    var message: String? = nil
    var initial = ""
    /// Whether the name may stay as it was (false for a rename).
    var allowsUnchanged = true
    let commit: (String) -> Void
    @State private var text: String
    @FocusState private var focused: Bool
    @Environment(\.dismiss) private var dismiss

    init(_ title: String, field: String, action: String, message: String? = nil, initial: String = "",
         allowsUnchanged: Bool = true, commit: @escaping (String) -> Void) {
        self.title = title
        self.field = field
        self.action = action
        self.message = message
        self.initial = initial
        self.allowsUnchanged = allowsUnchanged
        self.commit = commit
        _text = State(initialValue: initial)
    }

    private var clean: String { text.trimmingCharacters(in: .whitespacesAndNewlines) }
    private var canCommit: Bool { !clean.isEmpty && (allowsUnchanged || clean != initial) }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(field, text: $text)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit { if canCommit { finish() } }
                        .accessibilityIdentifier("name.field")
                } footer: {
                    if let message { Text(message) }
                }
                .cellBackground()
            }
            .groupedSheet()
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action, role: .confirm, action: finish)
                        .disabled(!canCommit)
                        .accessibilityIdentifier("name.confirm")
                }
            }
        }
        .presentationDetents([.medium])
        .onAppear { focused = true }
    }

    private func finish() {
        commit(clean)
        dismiss()
    }
}
