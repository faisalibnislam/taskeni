import SwiftUI

/// `DS.MultiSelect` / `DS.Select`: the field shell (36 tall, radius 5, border, shadow-xs) with the
/// choice and a chevron; choosing uses the system menu, with checkmarks for what's picked.
struct TKMultiSelect: View {
    let placeholder: String
    let options: [(value: String, label: String)]
    @Binding var selection: [String]

    var body: some View {
        Menu {
            ForEach(options, id: \.value) { o in
                Button {
                    if let i = selection.firstIndex(of: o.value) { selection.remove(at: i) } else { selection.append(o.value) }
                } label: {
                    if selection.contains(o.value) { Label(o.label, systemImage: "checkmark") } else { Text(o.label) }
                }
            }
            if !selection.isEmpty {
                Divider()
                Button("Clear", role: .destructive) { selection = [] }
            }
        } label: {
            TKFieldShell(text: summary, placeholder: selection.isEmpty)
        }
        .menuActionDismissBehavior(.disabled)
        .accessibilityLabel(Text(placeholder))
        .accessibilityValue(Text(selection.isEmpty ? "None" : summary))
    }

    private var summary: String {
        let names = options.filter { selection.contains($0.value) }.map(\.label)
        if names.isEmpty { return placeholder }
        return names.count == 1 ? names[0] : "\(names.count) selected"
    }
}

/// A single choice in the field shell.
struct TKSelect<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    var placeholder = "Choose"

    var body: some View {
        Menu {
            Picker(placeholder, selection: $selection) {
                ForEach(options, id: \.value) { Text($0.label).tag($0.value) }
            }
        } label: {
            TKFieldShell(text: options.first { $0.value == selection }?.label ?? placeholder, placeholder: false)
        }
    }
}

/// The input shell look for menus (fieldShellStyle, size md).
struct TKFieldShell: View {
    let text: String
    var placeholder = false

    var body: some View {
        HStack(spacing: 8) {
            Text(text).tkFont(.control(14, .regular)).foregroundStyle(placeholder ? TK.textPlaceholder : TK.textPrimary).lineLimit(1)
            Spacer(minLength: 0)
            TKIcon("chevron-down", size: 16).foregroundStyle(TK.textTertiary)
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, lineWidth: 1))
        .tkShadow(.xs)
        .contentShape(.rect)
    }
}

/// `sortControl`: "Sort: Due date" (secondary, sm, sliders icon) with a "Sort by" menu.
struct TKSortMenu<Key: Hashable>: View {
    let options: [(key: Key, label: String)]
    @Binding var selection: Key

    var body: some View {
        Menu {
            Section("Sort by") {
                ForEach(options, id: \.key) { o in
                    Button { selection = o.key } label: {
                        if o.key == selection { Label(o.label, systemImage: "checkmark") } else { Text(o.label) }
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                TKIcon("sliders-horizontal", size: 14)
                Text("Sort: " + (options.first { $0.key == selection }?.label ?? ""))
            }
            .tkFont(.control(13))
            .foregroundStyle(TK.textPrimary)
            .padding(.horizontal, 12)
            .frame(height: 28)
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TK.borderDefault, lineWidth: 1))
            .tkShadow(.xs)
        }
        .tkHitSlop()
    }
}

/// `DS.Tabs` (src/ds/navigation/Tabs.jsx): underlined tabs with counts, scrolling sideways when
/// they don't fit (phones).
struct TKTabs<Value: Hashable>: View {
    let items: [(value: Value, label: String, count: Int?)]
    @Binding var selection: Value

    var body: some View {
        ScrollView(.horizontal) {
            HStack(spacing: 0) {
                ForEach(items, id: \.value) { it in
                    let on = it.value == selection
                    Button { selection = it.value } label: {
                        HStack(spacing: 6) {
                            Text(it.label)
                            if let c = it.count {
                                Text("\(c)").font(.custom("Geist-Medium", size: 11, relativeTo: .caption2))
                                    .padding(.horizontal, 5).frame(minWidth: 18, minHeight: 18)
                                    .background(on ? TK.surfaceInverse : TK.surfaceMuted, in: .capsule)
                                    .foregroundStyle(on ? TK.textInverse : TK.textSecondary)
                            }
                        }
                        .tkFont(.control(14))
                        .foregroundStyle(on ? TK.textPrimary : TK.textSecondary)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 11)
                        .overlay(alignment: .bottom) {
                            if on { Rectangle().fill(TK.textPrimary).frame(height: 2).padding(.horizontal, 4).offset(y: 1) }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? [.isSelected] : [])
                }
            }
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
    }
}

/// `DS.Switch` with its label.
struct TKSwitch: View {
    let label: String
    @Binding var isOn: Bool

    var body: some View {
        Toggle(isOn: $isOn) { Text(label).tkFont(.bodySm).foregroundStyle(TK.textPrimary) }
            .toggleStyle(.switch)
            .tint(TK.accent)
            .fixedSize()
            .controlSize(.mini)
    }
}

/// `DS.SearchField`.
struct TKSearchField: View {
    let placeholder: String
    @Binding var text: String

    var body: some View {
        HStack(spacing: 8) {
            TKIcon("search", size: 16).foregroundStyle(TK.textTertiary)
            TextField(placeholder, text: $text, prompt: Text(placeholder).foregroundStyle(TK.textPlaceholder))
                .tkFont(.control(14, .regular))
                .foregroundStyle(TK.textPrimary)
                .submitLabel(.search)
                .autocorrectionDisabled()
            if !text.isEmpty {
                Button { text = "" } label: { TKIcon("x", size: 14).foregroundStyle(TK.textTertiary) }
                    .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text("Clear search"))
            }
        }
        .padding(.horizontal, 12)
        .frame(height: 36)
        .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, lineWidth: 1))
        .tkShadow(.xs)
    }
}

/// A date in a property row: the date as text (or "Add date"), a calendar popover to change it.
struct TKDateButton: View {
    let label: String
    let iso: String?
    let set: (String?) -> Void
    @State private var open = false
    @State private var date = Date()

    var body: some View {
        HStack(spacing: 8) {
            Button { date = iso.map(T.fromISO) ?? Date(); open = true } label: {
                Text(iso.map { T.fmtLong($0) } ?? "Add date")
                    .tkFont(.bodySm)
                    .foregroundStyle(iso == nil ? TK.textTertiary : TK.textPrimary)
            }
            .buttonStyle(.plain)
            .popover(isPresented: $open) {
                VStack(spacing: 8) {
                    DatePicker(label, selection: $date, displayedComponents: .date)
                        .datePickerStyle(.graphical)
                        .tint(TK.textPrimary)
                    HStack {
                        if iso != nil { TKButton("Clear", variant: .subtle, size: .sm) { set(nil); open = false } }
                        Spacer()
                        TKButton("Done", variant: .primary, size: .sm) { set(T.toISO(date)); open = false }
                    }
                }
                .padding(16)
                .frame(minWidth: 320)
                .presentationCompactAdaptation(.popover)
            }
            if iso != nil {
                Button { set(nil) } label: { TKIcon("x", size: 12).foregroundStyle(TK.textTertiary) }
                    .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text("Clear \(label.lowercased())"))
            }
        }
    }
}
