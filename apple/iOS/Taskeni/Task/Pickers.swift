import SwiftUI
import TaskeniKit

/// Due date with quick picks, a calendar, and an optional time.
struct DueDateSheet: View {
    let today: String
    /// Start dates have no time.
    var showsTime = true
    var title = "Due date"
    let onSave: (String?, String?) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var date: Date
    @State private var hasDate: Bool
    @State private var hasTime: Bool
    @State private var time: Date

    init(due: String?, time: String?, today: String, showsTime: Bool = true, title: String = "Due date", onSave: @escaping (String?, String?) -> Void) {
        self.today = today
        self.showsTime = showsTime
        self.title = title
        self.onSave = onSave
        let start = DueText.date(due) ?? DueText.date(today) ?? Date()
        _date = State(initialValue: start)
        _hasDate = State(initialValue: due != nil)
        _hasTime = State(initialValue: time != nil)
        var c = DateComponents()
        c.hour = time.flatMap { Int($0.prefix(2)) } ?? 9
        c.minute = time.flatMap { Int($0.suffix(2)) } ?? 0
        _time = State(initialValue: Calendar.current.date(from: c) ?? Date())
    }

    private var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            quick("Today", today)
                            quick("Tomorrow", DueText.add(1, to: today))
                            quick("Next week", DueText.nextWeek(from: today))
                            quick("In 2 weeks", DueText.add(14, to: today))
                        }
                        .padding(.vertical, 2)
                    }
                    .listRowInsets(EdgeInsets(top: 10, leading: 14, bottom: 10, trailing: 14))
                }
                Section {
                    DatePicker(title, selection: Binding(get: { date }, set: { date = $0; hasDate = true }), displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .environment(\.calendar, utc)
                        .environment(\.timeZone, TimeZone(identifier: "UTC")!)
                        .tint(Theme.ink)
                    if showsTime { Toggle("Time", isOn: $hasTime.animation()) }
                    if showsTime && hasTime {
                        DatePicker("At", selection: $time, displayedComponents: .hourAndMinute)
                    }
                }
                if hasDate {
                    Section {
                        Button("Remove \(title.lowercased())", role: .destructive) {
                            onSave(nil, nil)
                            dismiss()
                        }
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        let comps = Calendar.current.dateComponents([.hour, .minute], from: time)
                        let hhmm = String(format: "%02d:%02d", comps.hour ?? 9, comps.minute ?? 0)
                        onSave(DueText.string(date), showsTime && hasTime ? hhmm : nil)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private func quick(_ title: String, _ day: String) -> some View {
        let selected = hasDate && DueText.string(date) == day
        return Button {
            Haptics.select()
            if let d = DueText.date(day) { date = d; hasDate = true }
        } label: {
            Text(title)
                .font(.subheadline.weight(.medium))
                .padding(.horizontal, 14)
                .frame(height: 34)
                .background(selected ? Theme.action : Theme.muted, in: Capsule())
                .foregroundStyle(selected ? Theme.onAction : Theme.ink)
        }
        .buttonStyle(.plain)
    }
}

/// Assignees: people who can see the board.
struct PeoplePickerSheet: View {
    let people: [Person]
    @State var selected: Set<String>
    let onSave: (Set<String>) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    private var shown: [Person] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        return q.isEmpty ? people : people.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        NavigationStack {
            List {
                if people.isEmpty {
                    Text("Loading people…").foregroundStyle(Theme.ink3)
                }
                ForEach(shown) { p in
                    Button {
                        Haptics.select()
                        if selected.contains(p.id) { selected.remove(p.id) } else { selected.insert(p.id) }
                    } label: {
                        HStack(spacing: 12) {
                            Avatar(name: p.name, color: p.color, image: p.avatar, size: 32)
                            Text(p.name).foregroundStyle(Theme.ink)
                            Spacer()
                            if selected.contains(p.id) { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Theme.ink) }
                        }
                    }
                    .accessibilityAddTraits(selected.contains(p.id) ? .isSelected : [])
                }
            }
            .searchable(text: $query, prompt: "Search people")
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Assignees")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(selected); dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }
}

/// Labels from the task's board.
struct LabelPickerSheet: View {
    let labels: [LabelTag]
    @State var selected: Set<String>
    let onSave: (Set<String>) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                if labels.isEmpty {
                    Text("This board has no labels yet. Add them from the board's menu on the web.")
                        .font(.subheadline)
                        .foregroundStyle(Theme.ink3)
                }
                ForEach(labels) { l in
                    Button {
                        Haptics.select()
                        if selected.contains(l.name) { selected.remove(l.name) } else { selected.insert(l.name) }
                    } label: {
                        HStack {
                            LabelChip(name: l.name, tone: l.tone)
                            Spacer()
                            if selected.contains(l.name) { Image(systemName: "checkmark").fontWeight(.semibold).foregroundStyle(Theme.ink) }
                        }
                    }
                    .accessibilityAddTraits(selected.contains(l.name) ? .isSelected : [])
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle("Labels")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { onSave(selected); dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }
}

struct DescriptionEditorSheet: View {
    @State var text: String
    let onSave: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            TextEditor(text: $text)
                .focused($focused)
                .font(.body)
                .scrollContentBackground(.hidden)
                .padding(.horizontal, 12)
                .background(Theme.background)
                .navigationTitle("Description")
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) { Button("Cancel") { dismiss() } }
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") { onSave(text); dismiss() }.fontWeight(.semibold)
                    }
                    ToolbarItem(placement: .bottomBar) {
                        Text("Markdown works: **bold**, *italic*, lists, links.")
                            .font(.caption)
                            .foregroundStyle(Theme.ink3)
                    }
                }
                .onAppear { focused = true }
        }
    }
}
