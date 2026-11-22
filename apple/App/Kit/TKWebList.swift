import SwiftUI

/// A list in the web's look: each section a white group with the web's list corner (7, as its
/// DataTable and board lists), rows split by hairlines, on the page colour. It is still a system
/// `List`, so rows keep native swipe actions, context menus, pull to refresh and lazy loading; only
/// the group's shape is drawn here, because iOS 26's inset-grouped sections have their own, much
/// rounder corners and no way to set them.
///
/// Use it like `List { Section { rows } header: { … } }`. A row that shouldn't sit in a white group
/// (an empty state, a spinner) marks itself with `.tkListPlain()`.
struct TKWebList<Content: View>: View {
    /// The groups' corner: the web's list corner (7) by default; pass `TK.R.card` (8) for a list
    /// whose groups are cards.
    var radius: CGFloat
    let content: Content
    @Environment(\.horizontalSizeClass) private var hSize

    init(radius: CGFloat = TK.R.list, @ViewBuilder content: () -> Content) {
        self.radius = radius
        self.content = content()
    }

    var body: some View {
        let margin: CGFloat = hSize == .regular ? 20 : TK.pagePad
        List {
            ForEach(sections: content) { section in
                Section {
                    // One modifier per row, so every row is a single view and List can take row
                    // identities from the ForEach without running each row's body.
                    ForEach(section.content) { row in
                        row.modifier(TKWebListRow(plain: row.containerValues.tkListPlain,
                                                  fill: row.containerValues.tkListRowFill ?? TK.surface,
                                                  first: row.id == section.content.first?.id,
                                                  last: row.id == section.content.last?.id,
                                                  margin: margin, radius: radius))
                    }
                } header: {
                    // Headers line up with the rows' text, inside the group's margin.
                    section.header.padding(.horizontal, margin)
                } footer: {
                    section.footer.padding(.horizontal, margin)
                }
            }
        }
        // Grouped, not inset grouped: full-width cells that don't clip, so the group drawn in each
        // row's background (inset by `margin`) gives the corner.
        .listStyle(.grouped)
        .scrollContentBackground(.hidden)
        .background(TK.page)
    }
}

/// One row of a `TKWebList` group: its part of the white panel (rounded at the group's first and
/// last rows) and a hairline under it, inset to the text, except under the last. A `plain` row sits
/// on the page instead.
private struct TKWebListRow: ViewModifier {
    let plain: Bool
    let fill: Color
    let first: Bool
    let last: Bool
    let margin: CGFloat
    let radius: CGFloat
    @Environment(\.displayScale) private var scale

    func body(content: Content) -> some View {
        if plain {
            content.listRowSeparator(.hidden)
        } else {
            grouped(content)
        }
    }

    private func grouped(_ content: Content) -> some View {
        let r = radius
        return content
            .padding(.horizontal, margin)
            .listRowSeparator(.hidden)
            .listRowBackground(
                UnevenRoundedRectangle(topLeadingRadius: first ? r : 0, bottomLeadingRadius: last ? r : 0,
                                       bottomTrailingRadius: last ? r : 0, topTrailingRadius: first ? r : 0,
                                       style: .continuous)
                    .fill(fill)
                    .overlay(alignment: .bottom) {
                        if !last { Rectangle().fill(TK.borderSubtle).frame(height: 1 / scale).padding(.leading, 16) }
                    }
                    .padding(.horizontal, margin)
            )
    }
}

extension ContainerValues {
    /// A `TKWebList` row drawn on the page, outside the white groups.
    @Entry var tkListPlain = false
    /// A `TKWebList` row's own panel fill (the Inbox dims read cards); nil is the surface colour.
    @Entry var tkListRowFill: Color? = nil
}

extension View {
    /// Marks a `TKWebList` row (an empty state, a spinner) to sit on the page, not in a white group.
    func tkListPlain() -> some View {
        containerValue(\.tkListPlain, true).listRowBackground(Color.clear)
    }

    /// Fills this `TKWebList` row's part of the panel with `color`, keeping the group's inset and
    /// corners (a `listRowBackground` of its own would draw edge to edge, square).
    func tkListRowFill(_ color: Color) -> some View {
        containerValue(\.tkListRowFill, color)
    }
}
