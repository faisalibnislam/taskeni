import SwiftUI

/// `DS.Dialog` on a phone (src/ds/overlays/Dialog.jsx + responsive.css): a sheet from the bottom edge,
/// title (h3), description, × in the corner, the content, and a footer bar whose buttons share the
/// width. Use it as the content of `.sheet`. It is as tall as its content, up to the screen, then
/// scrolls. `large` (the web's forms, 480 px and wider) fills the screen on phones.
struct TKDialog<Content: View, Footer: View>: View {
    let title: String
    var description: String?
    var danger = false
    var large = false
    @ViewBuilder let content: Content
    @ViewBuilder let footer: Footer

    @Environment(\.dismiss) private var dismiss
    @State private var contentHeight: CGFloat = 0
    @State private var chromeHeight: CGFloat = 0

    init(_ title: String, description: String? = nil, danger: Bool = false, large: Bool = false,
         @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.title = title; self.description = description; self.danger = danger; self.large = large
        self.content = content(); self.footer = footer()
    }

    private var hasFooter: Bool { Footer.self != EmptyView.self }

    var body: some View {
        VStack(spacing: 0) {
            header.onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headH = $0; chromeHeight = headH + footH }
            ScrollView {
                VStack(alignment: .leading, spacing: 0) { content }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, 24).padding(.top, 16).padding(.bottom, hasFooter ? 20 : 22)
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { contentHeight = $0 }
            }
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            if hasFooter {
                HStack(spacing: 8) { footer }
                    .padding(.horizontal, 24).padding(.vertical, 20)
                    .frame(maxWidth: .infinity, alignment: .trailing)
                    .background(TK.surfaceSubtle.ignoresSafeArea(edges: .bottom))
                    .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { footH = $0; chromeHeight = headH + footH }
            }
        }
        .background(TK.surfaceDefault.ignoresSafeArea())
        .presentationDetents(large ? [.large] : [.height(max(120, contentHeight + chromeHeight))])
        .presentationDragIndicator(.hidden)
        .presentationCornerRadius(large ? nil : 8)
        .presentationBackground(TK.surfaceDefault)
    }

    @State private var headH: CGFloat = 0
    @State private var footH: CGFloat = 0

    private var header: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 8) {
                Text(title).tkFont(TKType.h3.with(tracking: -0.02)).foregroundStyle(danger ? TK.textDanger : TK.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                if let description { Text(description).tkFont(.bodySm).foregroundStyle(TK.textSecondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            TKIconButton("x", label: "Close", size: .sm) { dismiss() }
        }
        .padding(.top, 20).padding(.leading, 24).padding(.trailing, 20)
    }
}

extension TKDialog where Footer == EmptyView {
    init(_ title: String, description: String? = nil, danger: Bool = false, large: Bool = false, @ViewBuilder content: () -> Content) {
        self.init(title, description: description, danger: danger, large: large, content: content, footer: { EmptyView() })
    }
}

/// "Are you sure?" with a consequence (the controller's `confirm` dialog): Cancel and the action.
struct TKConfirm: Identifiable {
    let id = UUID()
    var title: String
    var message: String
    var action: String
    var danger = true
    var run: () -> Void
}

extension View {
    /// Shows a `TKConfirm` as the web's confirmation dialog.
    func tkConfirm(_ item: Binding<TKConfirm?>) -> some View {
        sheet(item: item) { c in
            TKDialog(c.title, description: c.message) { EmptyView() } footer: {
                TKButton("Cancel", variant: .secondary, fullWidth: true) { item.wrappedValue = nil }
                TKButton(c.action, variant: c.danger ? .destructive : .primary, fullWidth: true) { item.wrappedValue = nil; c.run() }
            }
        }
    }
}

/// A popover panel (DS.Popover): anchored to its control on every width, 12 padding, radius 6.
extension View {
    func tkPopover<C: View>(isPresented: Binding<Bool>, width: CGFloat? = 260, padding: CGFloat = 12, @ViewBuilder content: @escaping () -> C) -> some View {
        popover(isPresented: isPresented) {
            ScrollView { content().padding(padding) }
                .scrollBounceBehavior(.basedOnSize)
                .frame(width: width)
                .background(TK.surfaceDefault)
                .presentationBackground(TK.surfaceDefault)
                .presentationCompactAdaptation(.popover)
        }
    }
}
