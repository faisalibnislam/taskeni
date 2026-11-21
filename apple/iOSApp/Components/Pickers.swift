import SwiftUI
import TaskeniKit

// Pickers shared by the task page, Quick add and board filters. System lists, search, date
// pickers and sheets; each one returns its result through a closure when Done is tapped (or at
// once for single choices).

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
    let done: (_ day: String?, _ time: String?) -> Void
    @State private var date: Date
    @State private var hasTime: Bool
    @State private var time: Date
    private let hadDate: Bool
    @Environment(\.dismiss) private var dismiss

    init(title: String = String(localized: "Due date"), day: String?, time: String? = nil, today: String, allowsTime: Bool = true, done: @escaping (String?, String?) -> Void) {
        self.title = title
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
                    quick("Next week", icon: "calendar-days", day: DueText.nextWeek(from: today))
                    if hadDate {
                        Button(role: .destructive) { finish(nil) } label: { Label("Remove date", lucide: "x") }
                    }
                }
                .cellBackground()
                Section {
                    DatePicker(title, selection: $date, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                    if allowsTime {
                        Toggle("Time", isOn: $hasTime.animation(Motion.standard)).toggleStyle(TaskeniSwitchStyle())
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
