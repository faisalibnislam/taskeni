import SwiftUI
import TaskeniKit

/// The Inbox's filters: unread only, kinds of update, a person and a board.
struct InboxFiltersSheet: View {
    @Binding var filters: InboxFilters
    let people: [Person]
    let boards: [(id: String, name: String)]
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Toggle(isOn: $filters.unreadOnly) { Label("Unread Only", lucide: "eye") }.toggleStyle(TaskeniSwitchStyle())
                        .accessibilityIdentifier("inbox.filters.unread")
                }
                .cellBackground()
                Section("Kinds") {
                    ForEach(InboxModel.kinds) { k in
                        Button {
                            Haptics.select()
                            if filters.kinds.contains(k.value) { filters.kinds.remove(k.value) } else { filters.kinds.insert(k.value) }
                        } label: {
                            HStack {
                                Label(k.label, lucide: k.icon).foregroundStyle(Palette.ink)
                                Spacer()
                                if filters.kinds.contains(k.value) {
                                    Image(lucide: "check", size: 20).foregroundStyle(Palette.accent)
                                }
                            }
                            .contentShape(Rectangle())
                        }
                        .accessibilityAddTraits(filters.kinds.contains(k.value) ? .isSelected : [])
                    }
                }
                .cellBackground()
                Section {
                    Picker(selection: $filters.person) {
                        Text("Anyone").tag("all")
                        ForEach(people) { Text($0.name).tag($0.id) }
                    } label: { Label("From", lucide: "user") }
                    Picker(selection: $filters.board) {
                        Text("All Boards").tag("all")
                        ForEach(boards, id: \.id) { Text($0.name).tag($0.id) }
                    } label: { Label("Board", lucide: "columns-3") }
                }
                .cellBackground()
            }
            .groupedSheet()
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Filters apply as they change, so there's nothing to cancel: Clear All leads.
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear All") { Motion.perform { filters = InboxFilters() } }
                        .disabled(filters.count == 0)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { dismiss() }
                        .accessibilityIdentifier("inbox.filters.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
        .presentationSizing(.form)
    }
}

/// A task to set a reminder on with the date and time picker.
struct InboxRemindTarget: Identifiable {
    let taskId: String
    let title: String
    var current: Date?
    var id: String { taskId }
}

/// Remind me at a chosen date and time (it must be in the future).
struct InboxRemindSheet: View {
    let target: InboxRemindTarget
    @State private var date: Date
    @Environment(\.dismiss) private var dismiss

    init(target: InboxRemindTarget) {
        self.target = target
        let next = InboxModel.quickReminders().first?.at ?? .now.addingTimeInterval(3600)
        _date = State(initialValue: target.current.flatMap { $0 > .now ? $0 : nil } ?? next)
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    DatePicker("Remind Me", selection: $date, in: Date.now..., displayedComponents: [.date, .hourAndMinute])
                        .datePickerStyle(.graphical)
                } footer: {
                    if date <= .now { Text("Pick a time in the future.").foregroundStyle(Palette.danger) }
                    else { Text("The task comes back to the top of your Inbox then.") }
                }
                .cellBackground()
            }
            .groupedPage()
            .navigationTitle("Remind Me")
            .navigationSubtitle(target.title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Set Reminder", role: .confirm) {
                        AppState.shared.setReminder(task: target.taskId, at: date)
                        dismiss()
                    }
                    .disabled(date <= .now)
                }
            }
        }
        .presentationDetents([.large])
        .presentationSizing(.form)
    }
}
