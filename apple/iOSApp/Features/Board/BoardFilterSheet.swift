import SwiftUI
import TaskeniKit

/// The board's filters: quick toggles, then people, labels and priority (any of those picked).
/// Changes apply as they're made; Clear All turns everything off.
struct BoardFilterSheet: View {
    @Bindable var store: BoardStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            Form {
                Section("Quick") {
                    Toggle(isOn: $store.mine) { Label("Assigned to Me", lucide: "user") }.toggleStyle(TaskeniSwitchStyle())
                        .accessibilityIdentifier("board.filter.mine")
                    Toggle(isOn: $store.dueThisWeek) { Label("Due This Week", lucide: "calendar-days") }.toggleStyle(TaskeniSwitchStyle())
                    Toggle(isOn: $store.hideDone) { Label("Hide Done", lucide: "circle-check") }.toggleStyle(TaskeniSwitchStyle())
                }
                .cellBackground()
                if let people = store.detail?.people, !people.isEmpty {
                    Section("Assignees") {
                        ForEach(people) { p in
                            check(store.peopleFilter.contains(p.id), label: p.name) {
                                toggle(&store.peopleFilter, p.id)
                            } content: {
                                HStack(spacing: 12) {
                                    Avatar(name: p.name, color: p.color, image: p.avatar, size: 28)
                                    Text(p.name).foregroundStyle(Palette.ink)
                                }
                            }
                        }
                    }
                    .cellBackground()
                }
                if let labels = store.detail?.labels, !labels.isEmpty {
                    Section("Labels") {
                        ForEach(labels) { l in
                            check(store.labelFilter.contains(l.id), label: l.name) {
                                toggle(&store.labelFilter, l.id)
                            } content: {
                                LabelChip(name: l.name, tone: l.tone)
                            }
                        }
                    }
                    .cellBackground()
                }
                Section("Priority") {
                    ForEach(Palette.priorities.filter { $0 != "none" }, id: \.self) { p in
                        let look = Palette.priority(p)
                        check(store.priorityFilter.contains(p), label: look.label) {
                            toggle(&store.priorityFilter, p)
                        } content: {
                            HStack(spacing: 10) {
                                Icon(look.icon, size: 18, weight: 2.25).foregroundStyle(look.ink)
                                Text(look.label).foregroundStyle(Palette.ink)
                            }
                        }
                    }
                }
                .cellBackground()
            }
            .groupedSheet()
            .navigationTitle("Filters")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // Filters apply as they change, so there's nothing to cancel: Clear All leads.
                ToolbarItem(placement: .topBarLeading) {
                    Button("Clear All") { Motion.perform { store.clearFilters() } }
                        .disabled(!store.filtersActive)
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(role: .confirm) { dismiss() }
                        .accessibilityIdentifier("board.filter.done")
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func toggle(_ set: inout Set<String>, _ id: String) {
        Haptics.select()
        if set.contains(id) { set.remove(id) } else { set.insert(id) }
    }

    private func check<C: View>(_ on: Bool, label: String, action: @escaping () -> Void, @ViewBuilder content: () -> C) -> some View {
        Button(action: action) {
            HStack {
                content()
                Spacer()
                if on { Image(lucide: "check", size: 20, weight: 2.25).foregroundStyle(Palette.accent) }
            }
            .contentShape(Rectangle())
        }
        .accessibilityLabel(label)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
