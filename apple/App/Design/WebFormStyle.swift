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
            VStack(alignment: .leading, spacing: 16) {
                ForEach(sections: content) { section in
                    WebFormSection(section: section)
                }
            }
            .padding(.horizontal, hSize == .regular ? 32 : 16)
            .padding(.top, hSize == .regular ? 8 : 12)
            .padding(.bottom, 24)
            .frame(maxWidth: 900, alignment: .leading)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(Theme.background)
        .environment(\.inWebForm, true)
        .textFieldStyle(WebFieldStyle())
        .labeledContentStyle(WebRowStyle())
        .toggleStyle(WebToggleStyle())
    }
}

private struct WebFormSection: View {
    let section: SectionConfiguration

    var body: some View {
        let hasHeader = !section.header.isEmpty
        let hasFooter = !section.footer.isEmpty
        VStack(alignment: .leading, spacing: 0) {
            if hasHeader || hasFooter {
                VStack(alignment: .leading, spacing: 4) {
                    if hasHeader {
                        section.header
                            .font(.geist(size: 12.5, weight: .medium, relativeTo: .footnote))
                            .textCase(.uppercase)
                            .foregroundStyle(Theme.ink)
                    }
                    if hasFooter {
                        section.footer
                            .font(.geist(size: 13, relativeTo: .footnote))
                            .foregroundStyle(Theme.ink2)
                            .textCase(nil)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.top, 16)
                .padding(.bottom, 6)
            }
            ForEach(subviews: section.content) { row in
                if row.id != section.content.first?.id {
                    Rectangle().fill(Web.borderSubtle).frame(height: 1).padding(.leading, 18)
                }
                row
                    .font(.geist(size: 14, relativeTo: .subheadline))
                    .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
                    .padding(.horizontal, 18)
                    .padding(.vertical, 4)
            }
            .padding(.bottom, hasHeader || hasFooter ? 6 : 0)
        }
        .padding(.vertical, hasHeader || hasFooter ? 0 : 4)
        .frame(maxWidth: .infinity, alignment: .leading)
        .webPanel()
    }
}

/// The web's inputs: white, outlined, 5pt corners.
struct WebFieldStyle: TextFieldStyle {
    func _body(configuration: TextField<Self._Label>) -> some View {
        configuration
            .font(.geist(size: 14, relativeTo: .subheadline))
            .padding(.horizontal, 10)
            .frame(minHeight: 36)
            .background(Theme.card, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 5, style: .continuous).strokeBorder(Web.border))
    }
}

/// "Label …… value" rows (LabeledContent, and Pickers and pickers' labels inside it).
struct WebRowStyle: LabeledContentStyle {
    func makeBody(configuration: Configuration) -> some View {
        HStack(spacing: 12) {
            configuration.label.foregroundStyle(Theme.ink)
            Spacer(minLength: 8)
            configuration.content.foregroundStyle(Theme.ink2)
        }
    }
}

/// A switch with its label on the left, as rows on the web.
struct WebToggleStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(isOn: configuration.$isOn) { configuration.label }
            .toggleStyle(.switch)
            .tint(Theme.action)
    }
}

extension EnvironmentValues {
    /// True inside a Form drawn by `WebFormStyle` (pickers there show their label themselves).
    @Entry var inWebForm = false
}

/// A Picker that keeps its label in web-style forms ("Appearance ……… Light ⌄"); anywhere else
/// (menus, toolbars) it's a plain Picker.
struct WebPicker<Value: Hashable, Content: View, Label: View>: View {
    let selection: Binding<Value>
    @ViewBuilder let content: () -> Content
    @ViewBuilder let label: () -> Label
    @Environment(\.inWebForm) private var inWebForm

    init(selection: Binding<Value>, @ViewBuilder content: @escaping () -> Content, @ViewBuilder label: @escaping () -> Label) {
        self.selection = selection
        self.content = content
        self.label = label
    }

    var body: some View {
        if inWebForm {
            HStack(spacing: 12) {
                label().foregroundStyle(Theme.ink)
                Spacer(minLength: 8)
                Picker(selection: selection, content: content, label: label)
                    .labelsHidden()
                    .tint(Theme.ink2)
            }
        } else {
            Picker(selection: selection, content: content, label: label)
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
