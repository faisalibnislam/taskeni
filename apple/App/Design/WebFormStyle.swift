import SwiftUI

/// Forms as the web app draws its settings: each section a white panel with an 8pt corner, its
/// title in small caps and its note under the title, rows split by hairlines; inputs outlined.
/// Set once at the root (`.formStyle(WebFormStyle())`), so every Form in the app follows it.
struct WebFormStyle: FormStyle {
    func makeBody(configuration: Configuration) -> some View {
        WebFormBody(content: configuration.content)
    }
}

private struct WebFormBody<Content: View>: View {
    let content: Content
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                ForEach(sections: content) { section in
                    WebFormSection(section: section)
                }
            }
            .padding(.horizontal, hSize == .regular ? 32 : 16)
            .padding(.top, hSize == .regular ? 8 : 12)
            .padding(.bottom, 8)
            .frame(maxWidth: 760, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        // Part of the page's end margin is kept clear of the content: the system scrolls a focused
        // field only to the keyboard's edge, so a row's lower half sat behind the keyboard.
        .safeAreaPadding(.bottom, 24)
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .background(TK.page)
        .environment(\.inWebForm, true)
        .textFieldStyle(WebInlineFieldStyle())
        .labeledContentStyle(WebRowStyle())
        .toggleStyle(WebToggleStyle())
    }
}

/// A form section as a settings group: its label above the white group, the rows inside split by
/// hairlines inset to the text, and its note under the group.
private struct WebFormSection: View {
    let section: SectionConfiguration

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if !section.header.isEmpty {
                section.header
                    .font(TK.Font.label)
                    .foregroundStyle(TK.ink2)
                    .textCase(nil)
                    .padding(.horizontal, 4)
                    .accessibilityAddTraits(.isHeader)
            }
            VStack(alignment: .leading, spacing: 0) {
                ForEach(subviews: section.content) { row in
                    if row.id != section.content.first?.id {
                        Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.leading, 16)
                    }
                    row
                        .font(TK.Font.body)
                        .foregroundStyle(TK.ink)
                        .frame(maxWidth: .infinity, minHeight: 48, alignment: .leading)
                        .padding(.horizontal, 16)
                        .padding(.vertical, 2)
                }
            }
            .padding(.vertical, 2)
            .frame(maxWidth: .infinity, alignment: .leading)
            .tkCard(padding: 0)
            if !section.footer.isEmpty {
                section.footer
                    .font(TK.Font.secondary)
                    .foregroundStyle(TK.ink2)
                    .textCase(nil)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 4)
            }
        }
    }
}

/// Fields inside a form row: the row is the container, so the field is plain, with its text
/// where the row puts it (right-aligned after a label, full width on its own).
struct WebInlineFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .font(TK.Font.body)
            .foregroundStyle(TK.ink)
            .frame(minHeight: 44)
    }
}

/// The web's inputs: white, outlined, 5pt corners.
struct WebFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .font(TK.Font.body)
            .foregroundStyle(TK.ink)
            .padding(.horizontal, 12)
            .frame(minHeight: 40)
            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.border))
    }
}

/// "Label …… value" rows (LabeledContent, and Pickers and pickers' labels inside it).
struct WebRowStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label.foregroundStyle(TK.ink)
            Spacer(minLength: 8)
            configuration.content.foregroundStyle(TK.ink2)
        }
    }
}

/// DS.Switch with its label on the left, as rows on the web: a 38×22 rounded track (ink when on,
/// sage when off) and a white knob that slides across.
struct WebToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        TKSwitchRow(configuration: configuration)
    }
}

private struct TKSwitchRow: View {
    let configuration: ToggleStyle.Configuration
    @Environment(\.isEnabled) private var enabled
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let on = configuration.isOn
        Button {
            Haptics.select()
            tkWithAnimation(TK.Motion.normal) { configuration.isOn.toggle() }
        } label: {
            HStack(spacing: 12) {
                configuration.label.foregroundStyle(TK.ink).frame(maxWidth: .infinity, alignment: .leading)
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(on ? TK.accent : Color(platform: PlatformColor(hex: 0x98A19B)))
                    .frame(width: 38, height: 22)
                    .overlay(alignment: on ? .trailing : .leading) {
                        RoundedRectangle(cornerRadius: 6, style: .continuous)
                            .fill(on || scheme == .light ? TK.surface : Color(platform: PlatformColor(hex: 0x2E3330)))
                            .frame(width: 18, height: 18)
                            .shadow(color: .black.opacity(0.2), radius: 1, y: 1)
                            .padding(2)
                    }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .opacity(enabled ? 1 : 0.5)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isToggle)
        .accessibilityValue(on ? "On" : "Off")
    }
}

extension EnvironmentValues {
    /// True inside a Form drawn by `WebFormStyle`.
    @Entry var inWebForm = false
    /// A picker drawn as a filter button ("Board: All boards ⌄") rather than a settings row.
    @Entry var tkFilterPicker = false
}

/// A Picker that keeps its label in web-style forms ("Appearance ……… Light ⌄"); anywhere else
/// (menus, toolbars) it's a plain Picker.
struct WebPicker<Value: Hashable, Content: View, Label: View>: View {
    let selection: Binding<Value>
    @ViewBuilder let content: () -> Content
    @ViewBuilder let label: () -> Label
    @Environment(\.tkFilterPicker) private var filter
    private var inWebForm: Bool { !filter }

    init(selection: Binding<Value>, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: @escaping () -> Label) {
        self.selection = selection
        self.content = content
        self.label = label
    }

    @State private var open = false

    /// A row showing the label and the chosen option; tapping it opens the options in a sheet
    /// (DS.Select / DropdownMenu), the chosen one ticked. Options are read from the content's tags.
    var body: some View {
        Button { open = true } label: {
            HStack(spacing: 8) {
                if inWebForm {
                    label().foregroundStyle(TK.ink)
                    Spacer(minLength: 8)
                } else {
                    HStack(spacing: 0) { label(); Text(":") }.foregroundStyle(TK.ink2)
                }
                Group(subviews: content()) { options in
                    ForEach(options) { o in
                        if o.containerValues.tag(for: Value.self) == selection.wrappedValue {
                            o.lineLimit(1).foregroundStyle(inWebForm ? TK.ink2 : TK.ink)
                        }
                    }
                }
                TKIcon("chevron-down", size: 14).foregroundStyle(TK.ink3)
            }
            .font(inWebForm ? TK.Font.body : TK.Font.label)
            .padding(.horizontal, inWebForm ? 0 : 10)
            .tkControlHeight(inWebForm ? 36 : 32)
            .background {
                if !inWebForm {
                    RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).fill(TK.surface)
                        .overlay(RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.border))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows the choices")
        .tkSheet(isPresented: $open) {
            WebPickerOptions(selection: selection, content: content, label: label)
        }
    }
}

private struct WebPickerOptions<Value: Hashable, Content: View, Label: View>: View {
    let selection: Binding<Value>
    let content: () -> Content
    let label: () -> Label
    @Environment(\.tkDismiss) private var dismiss

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            label()
                .font(TK.Font.headline)
                .foregroundStyle(TK.ink)
                .padding(.horizontal, 20)
                .padding(.bottom, 8)
            ScrollView {
                VStack(spacing: 0) {
                    Group(subviews: content()) { options in
                        ForEach(options) { o in
                            let value = o.containerValues.tag(for: Value.self)
                            let on = value == selection.wrappedValue
                            Button {
                                Haptics.select()
                                if let value { selection.wrappedValue = value }
                                dismiss()
                            } label: {
                                HStack(spacing: 12) {
                                    o.font(TK.Font.body).foregroundStyle(TK.ink).lineLimit(1)
                                    Spacer(minLength: 8)
                                    if on { TKIcon("check", size: 16).foregroundStyle(TK.ink) }
                                }
                                .padding(.horizontal, 12)
                                .frame(minHeight: 46)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(TKRowPressStyle())
                            .disabled(value == nil)
                            .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                        }
                    }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 16)
            }
            .scrollIndicators(.hidden)
            .frame(maxHeight: 460)
            .fixedSize(horizontal: false, vertical: true)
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
