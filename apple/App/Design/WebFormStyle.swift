import SwiftUI

// Forms are the system's grouped forms (set at the root). This file keeps the one picker the
// screens share, on the native menu picker.

extension EnvironmentValues {
    /// A picker drawn as a filter button ("Board: All boards ⌄") rather than a settings row.
    @Entry var tkFilterPicker = false
}

/// A choice from a few options, on the system's menu picker: in a form, the row shows the label and
/// the chosen option ("Appearance ……… Light ⌃⌄"); as a filter (`\.tkFilterPicker`), a compact
/// bordered button ("Board: All boards ⌄"). Options are the content's tagged views.
struct WebPicker<Value: Hashable, Content: View, Label: View>: View {
    let selection: Binding<Value>
    @ViewBuilder let content: () -> Content
    @ViewBuilder let label: () -> Label
    @Environment(\.tkFilterPicker) private var filter

    init(selection: Binding<Value>, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: @escaping () -> Label) {
        self.selection = selection
        self.content = content
        self.label = label
    }

    var body: some View {
        if filter {
            Menu {
                Picker(selection: selection, content: content, label: label).pickerStyle(.inline)
            } label: {
                HStack(spacing: 6) {
                    HStack(spacing: 0) { label(); Text(":") }.foregroundStyle(TK.ink2)
                    Group(subviews: content()) { options in
                        ForEach(options) { o in
                            if o.containerValues.tag(for: Value.self) == selection.wrappedValue { o.lineLimit(1).foregroundStyle(TK.ink) }
                        }
                    }
                    Image(systemName: "chevron.down").font(.system(size: 11, weight: .semibold)).foregroundStyle(TK.ink3)
                }
                .font(TK.Font.subheadline)
                .padding(.horizontal, 12)
                .frame(minHeight: 36)
                .background(TK.surface, in: Capsule())
                .overlay(Capsule().strokeBorder(TK.border))
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
        } else {
            Picker(selection: selection, content: content, label: label)
                .pickerStyle(.menu)
                .tint(TK.ink2)
        }
    }
}

extension WebPicker where Label == Text {
    init(_ titleKey: LocalizedStringKey, selection: Binding<Value>, @ViewBuilder content: @escaping () -> Content) {
        self.init(selection: selection, content: content) { Text(titleKey) }
    }

    @_disfavoredOverload
    init<S: StringProtocol>(_ title: S, selection: Binding<Value>, @ViewBuilder content: @escaping () -> Content) {
        self.init(selection: selection, content: content) { Text(title) }
    }
}
