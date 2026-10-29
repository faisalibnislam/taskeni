import SwiftUI
import TaskeniKit

// The task screen's pickers, drawn as the web's popovers inside the kit's sheets (.tkSheet): no
// system navigation bars, lists or date pickers. Each closes itself with \.tkDismiss.

/// Due or start date: quick picks and the month grid, an optional time for due dates, and Remove.
struct DueDateSheet: View {
    let today: String
    var showsTime = true
    var title = "Due date"
    let current: String?
    let onSave: (String?, String?) -> Void
    @Environment(\.tkDismiss) private var dismiss
    @State private var time: String?

    init(due: String?, time: String?, today: String, showsTime: Bool = true, title: String = "Due date", onSave: @escaping (String?, String?) -> Void) {
        self.today = today
        self.showsTime = showsTime
        self.title = title
        self.current = due
        self.onSave = onSave
        _time = State(initialValue: time)
    }

    /// DS.TimePicker's common times, plus whatever the task already has.
    private var times: [String?] {
        var t: [String?] = [nil, "09:00", "12:00", "15:00", "17:00"]
        if let time, !t.contains(time) { t.append(time) }
        return t
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            TKDatePicker(today: today, selected: current) { day in onSave(day, showsTime ? time : nil) }
            if showsTime {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Time").font(TK.Font.label).foregroundStyle(TK.ink2)
                    ScrollView(.horizontal) {
                        HStack(spacing: 6) {
                            ForEach(times, id: \.self) { t in
                                let on = t == time
                                Button {
                                    Haptics.select()
                                    tkWithAnimation(TK.Motion.fast) { time = t }
                                    // With a date already set, a new time saves at once.
                                    if current != nil { onSave(current, t) }
                                } label: {
                                    Text(DueText.time(t) ?? "No time")
                                        .font(TK.Font.label)
                                        .foregroundStyle(on ? TK.onAccent : TK.ink)
                                        .padding(.horizontal, 10)
                                        .frame(height: 30)
                                        .background(on ? TK.accent : TK.surface, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                                        .overlay(RoundedRectangle(cornerRadius: TK.R.md, style: .continuous).strokeBorder(on ? .clear : TK.border))
                                        .contentShape(Rectangle())
                                }
                                .buttonStyle(TKPressStyle())
                                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                            }
                        }
                    }
                    .scrollIndicators(.hidden)
                }
                .padding(.horizontal, 16)
            }
            if current != nil {
                TKButton("Remove \(title.lowercased())", icon: "x", variant: .destructiveSubtle, size: .sm) {
                    dismiss()
                    onSave(nil, nil)
                }
                .padding(.horizontal, 16)
                .padding(.top, 14)
            }
        }
        .padding(.bottom, 20)
    }
}

/// Assignees: people who can see the board. Each tap adds or removes someone straight away.
struct PeoplePickerSheet: View {
    let people: [Person]
    @State var selected: Set<String>
    let onSave: (Set<String>) -> Void
    @State private var query = ""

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
                            HStack(spacing: 9) {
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

/// Labels from the task's board, toggled straight away.
struct LabelPickerSheet: View {
    let labels: [LabelTag]
    @State var selected: Set<String>
    let onSave: (Set<String>) -> Void

    var body: some View {
        ScrollView {
            VStack(spacing: 1) {
                if labels.isEmpty {
                    TKEmptyState(icon: "tag", title: "No labels yet", message: "Add labels to this board from its settings.")
                }
                ForEach(labels) { l in
                    let on = selected.contains(l.name)
                    Button {
                        Haptics.select()
                        if on { selected.remove(l.name) } else { selected.insert(l.name) }
                        onSave(selected)
                    } label: {
                        HStack(spacing: 10) {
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
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 16)
        }
        .scrollIndicators(.hidden)
        .frame(maxHeight: 440)
    }
}

/// DS.EditableDescription on a phone: the text area, a Markdown hint, Cancel and Save.
struct DescriptionEditorSheet: View {
    @State var text: String
    let onSave: (String) -> Void
    @Environment(\.tkDismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            TKTextArea(placeholder: "Add a description. What does done look like? Markdown works.", text: $text, minLines: 6)
            Text("Markdown works: **bold**, *italic*, lists, links.").font(TK.Font.meta).foregroundStyle(TK.ink3)
            HStack(spacing: 8) {
                Spacer()
                TKButton("Cancel", variant: .subtle) { dismiss() }
                TKButton("Save", variant: .primary) {
                    dismiss()
                    onSave(text)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.bottom, 20)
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
                .overlay(RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).strokeBorder(focused ? TK.focus : TK.border))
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
