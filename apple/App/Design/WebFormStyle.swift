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
            .overlay { RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.border) }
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

/// The system switch, tinted Taskeni ink.
struct WebToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration).toggleStyle(.switch).tint(TK.accent)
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
    @Environment(\.inWebForm) private var formRow
    private var inWebForm: Bool { !filter }

    init(selection: Binding<Value>, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: @escaping () -> Label) {
        self.selection = selection
        self.content = content
        self.label = label
    }

    /// In a form: the system menu picker row ("Appearance … Light ⌃⌄"). As a filter: a bordered
    /// button reading "Board: All boards" that opens the same menu.
    var body: some View {
        if inWebForm && formRow {
            // A web form row: the label on the left, the menu on the right (outside a system
            // Form a menu picker shows only its value).
            LabeledContent {
                Picker(selection: selection, content: content, label: label)
                    .pickerStyle(.menu)
                    .labelsHidden()
                    .tint(TK.ink2)
            } label: {
                label()
            }
        } else if inWebForm {
            Picker(selection: selection, content: content, label: label)
                .pickerStyle(.menu)
        } else {
            Menu {
                Picker(selection: selection, content: content, label: label)
                    .pickerStyle(.inline)
            } label: {
                HStack(spacing: 4) {
                    HStack(spacing: 0) { label(); Text(":") }.foregroundStyle(.secondary)
                    Group(subviews: content()) { options in
                        ForEach(options) { o in
                            if o.containerValues.tag(for: Value.self) == selection.wrappedValue { o.lineLimit(1) }
                        }
                    }
                    Image(systemName: "chevron.down").font(.caption.weight(.semibold))
                }
                .font(.subheadline)
            }
            .buttonStyle(.bordered)
            .tint(TK.ink)
            .controlSize(.small)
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
