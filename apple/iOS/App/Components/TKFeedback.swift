import SwiftUI

/// A feature card (`Section`, src/app-view/features/ui.jsx): 24 padding, radius 8, a semibold title,
/// a one-line explanation, actions beside it (under it on phones), then the controls. `danger`
/// outlines it in red.
struct TKSection<Content: View, Actions: View>: View {
    let title: String
    var description: String?
    var danger = false
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    init(_ title: String, description: String? = nil, danger: Bool = false, @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions) {
        self.title = title; self.description = description; self.danger = danger; self.content = content(); self.actions = actions()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            // Beside the title when it fits, under it when it doesn't (flex-wrap).
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) { heading.frame(minWidth: 260, maxWidth: .infinity, alignment: .leading); HStack(spacing: 8) { actions } }
                VStack(alignment: .leading, spacing: 12) { heading; FlowRow(spacing: 8) { actions } }
            }
            if Content.self != EmptyView.self { VStack(alignment: .leading, spacing: 0) { content }.padding(.top, 16) }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tkCard(shadow: .xs, border: danger ? TK.borderDanger : TK.borderSubtle)
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).tkFont(TKType.cardTitle.with(weight: .semibold)).foregroundStyle(danger ? TK.textDanger : TK.textPrimary)
                .accessibilityAddTraits(.isHeader)
            if let description { Text(description).tkFont(.bodySm).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

extension TKSection where Actions == EmptyView {
    init(_ title: String, description: String? = nil, danger: Bool = false, @ViewBuilder content: () -> Content) {
        self.init(title, description: description, danger: danger, content: content, actions: { EmptyView() })
    }
}

/// `Row` (features/ui.jsx): title and meta on the left, controls on the right (or under them).
struct TKSettingRow<Controls: View>: View {
    let title: String
    var meta: String?
    var first = false
    @ViewBuilder let controls: Controls

    init(_ title: String, meta: String? = nil, first: Bool = false, @ViewBuilder controls: () -> Controls) {
        self.title = title; self.meta = meta; self.first = first; self.controls = controls()
    }

    var body: some View {
        FlowRow(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                if let meta { Text(meta).tkFont(.meta).foregroundStyle(TK.textTertiary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) { controls }
        }
        .padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .overlay(alignment: .top) { if !first { Rectangle().fill(TK.borderSubtle).frame(height: 1) } }
    }
}

/// `Note` (features/ui.jsx).
struct TKNote: View {
    let text: String
    var warning = false
    var icon: String?

    init(_ text: String, warning: Bool = false, icon: String? = nil) { self.text = text; self.warning = warning; self.icon = icon }

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            if let icon { TKIcon(icon, size: 16).foregroundStyle(TK.textTertiary).padding(.top, 2) }
            Text(LocalizedStringKey(text)).tkFont(.bodySm).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(warning ? TK.surfaceWarningSubtle : TK.surfaceSubtle, in: .rect(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
    }
}

/// `SecretBox` (features/ui.jsx): a token shown once, selectable, with Copy.
struct TKSecretBox: View {
    var label: String?
    let value: String
    var onCopied: (() -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let label { Text(label).tkFont(.label).foregroundStyle(TK.textSecondary) }
            HStack(spacing: 8) {
                Text(value).font(.system(size: 13, design: .monospaced)).foregroundStyle(TK.textPrimary).textSelection(.enabled)
                    .padding(.horizontal, 12).padding(.vertical, 8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(TK.surfaceSunken, in: .rect(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TK.borderSubtle, lineWidth: 1))
                TKButton("Copy", icon: "copy", size: .sm) { UIPasteboard.general.string = value; onCopied?() }
            }
        }
    }
}

/// `DS.InfoTip`: a quiet ⓘ; a tap shows the explanation.
struct TKInfoTip: View {
    let text: String
    @State private var open = false

    init(_ text: String) { self.text = text }

    var body: some View {
        Button { open.toggle() } label: { TKIcon("info", size: 14).foregroundStyle(TK.textTertiary) }
            .buttonStyle(.plain).tkHitSlop()
            .accessibilityLabel(Text("More info")).accessibilityHint(Text(text))
            .popover(isPresented: $open) {
                Text(text).tkFont(TKType.meta).foregroundStyle(TK.textInverse)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, 12).padding(.vertical, 8).frame(width: 240, alignment: .leading)
                    .presentationBackground(TK.surfaceInverse)
                    .presentationCompactAdaptation(.popover)
            }
    }
}

/// `DS.ErrorState`: a banner, or a centred page state with an action.
struct TKErrorState: View {
    enum Tone { case error, warning, info }
    var tone: Tone = .error
    let title: String
    var description: String?
    var page = false
    var action: (label: String, run: () -> Void)?

    var body: some View {
        let (icon, color, tint, ink): (String, Color, Color, Color) = switch tone {
        case .error: ("triangle-alert", TK.stateDanger, TK.surfaceDangerSubtle, TK.textDanger)
        case .warning: ("circle-alert", TK.stateWarning, TK.surfaceWarningSubtle, TK.textWarning)
        case .info: ("info", TK.stateInfo, TK.surfaceInfoSubtle, TK.textInfo)
        }
        if page {
            VStack(spacing: 4) {
                TKIcon(icon, size: 24, strokeWidth: 1.25).foregroundStyle(ink).frame(width: 52, height: 52)
                    .background(tint, in: .rect(cornerRadius: 7)).padding(.bottom, 12)
                Text(title).tkFont(.h4).foregroundStyle(TK.textPrimary)
                if let description { Text(description).tkFont(.bodySm).foregroundStyle(TK.textSecondary).frame(maxWidth: 340) }
                if let action { TKButton(action.label, action: action.run).padding(.top, 16) }
            }
            .multilineTextAlignment(.center).padding(.vertical, 48).padding(.horizontal, 24).frame(maxWidth: .infinity)
        } else {
            HStack(alignment: .top, spacing: 12) {
                TKIcon(icon, size: 16).foregroundStyle(ink).padding(.top, 1)
                VStack(alignment: .leading, spacing: 2) {
                    Text(title).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(ink)
                    if let description { Text(description).tkFont(.meta).foregroundStyle(TK.textSecondary) }
                }
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                if let action { TKButton(action.label, size: .sm, action: action.run) }
            }
            .padding(12)
            .background(tint, in: .rect(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(color.opacity(0.2), lineWidth: 1))
        }
    }
}

/// `DS.Skeleton`: a shimmering placeholder (still with Reduce Motion).
struct TKSkeleton: View {
    var width: CGFloat?
    var height: CGFloat = 60
    var radius: CGFloat = 5
    @State private var on = false
    @Environment(\.accessibilityReduceMotion) private var still

    var body: some View {
        RoundedRectangle(cornerRadius: radius).fill(TK.sage150).opacity(on ? 0.45 : 1)
            .frame(width: width, height: height).frame(maxWidth: width == nil ? .infinity : nil)
            .onAppear { if !still { withAnimation(.easeInOut(duration: 0.75).repeatForever(autoreverses: true)) { on = true } } }
            .accessibilityHidden(true)
    }
}

/// `DS.ProgressBar`.
struct TKProgressBar: View {
    let value: Double
    var max: Double = 100
    var color: Color = TK.accent
    var height: CGFloat = 6
    var label = "Progress"

    var body: some View {
        let pct = max > 0 ? Swift.max(0, min(1, value / max)) : 0
        GeometryReader { g in
            RoundedRectangle(cornerRadius: 8).fill(TK.surfaceMuted)
                .overlay(alignment: .leading) { RoundedRectangle(cornerRadius: 8).fill(color).frame(width: g.size.width * pct) }
        }
        .frame(height: height).clipShape(.rect(cornerRadius: 8))
        .animation(TKMotion.slowOut, value: pct)
        .accessibilityElement().accessibilityLabel(Text(label)).accessibilityValue(Text("\(Int((pct * 100).rounded()))%"))
    }
}

/// `DS.DataTable`: hairline rows, a subtle header, sortable columns, scrolling sideways on phones.
/// Every column has a fixed width; the row tap opens.
struct TKDataTable<Row: Identifiable>: View {
    struct Column: Identifiable {
        let id: String
        let label: String
        let width: CGFloat
        var alignment: Alignment = .leading
        var sortable = false
        let cell: (Row) -> AnyView

        init<C: View>(_ id: String, _ label: String, width: CGFloat, alignment: Alignment = .leading, sortable: Bool = false,
                      @ViewBuilder cell: @escaping (Row) -> C) {
            self.id = id; self.label = label; self.width = width; self.alignment = alignment; self.sortable = sortable
            self.cell = { AnyView(cell($0)) }
        }
    }

    let columns: [Column]
    let rows: [Row]
    var sort: (key: String, asc: Bool)?
    var onSort: ((String) -> Void)?
    var onOpen: ((Row) -> Void)?
    var selected: Set<Row.ID> = []
    @State private var available: CGFloat = 0

    var body: some View {
        let total = columns.reduce(0) { $0 + $1.width }
        // Wider than its columns: the first flexible (widest) column takes the rest.
        let spare = Swift.max(0, available - total)
        let widest = columns.max { $0.width < $1.width }?.id
        let w = { (c: Column) -> CGFloat in c.width + (c.id == widest ? spare : 0) }
        ScrollView(.horizontal) {
            LazyVStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 0) { ForEach(columns) { header($0, w($0)) } }.padding(.bottom, 1)
                    .background(TK.surfaceSubtle)
                    .overlay(alignment: .bottom) { line }
                ForEach(rows) { r in
                    HStack(spacing: 0) {
                        ForEach(columns) { c in
                            c.cell(r).tkFont(.bodySm).foregroundStyle(TK.textPrimary)
                                .padding(.horizontal, 16).padding(.vertical, 12).frame(width: w(c), alignment: c.alignment)
                        }
                    }
                    .frame(minHeight: 44)
                    .padding(.bottom, r.id == rows.last?.id ? 0 : 1) // the row's border adds to its height
                    .background(selected.contains(r.id) ? TK.surfaceAccentSubtle : .clear)
                    .contentShape(.rect)
                    .onTapGesture { onOpen?(r) }
                    .accessibilityElement(children: .contain)
                    .overlay(alignment: .bottom) { if r.id != rows.last?.id { line } }
                }
            }
            .frame(width: Swift.max(total, available), alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
        .padding(1) // inside the card's border
        .clipShape(.rect(cornerRadius: 7))
        .tkCard(radius: 7, shadow: .xs)
    }

    private var line: some View { Rectangle().fill(TK.borderSubtle).frame(height: 1) }

    private func header(_ c: Column, _ width: CGFloat) -> some View {
        let on = sort?.key == c.id
        return Button { if c.sortable { onSort?(c.id) } } label: {
            HStack(spacing: 4) {
                Text(c.label).lineLimit(1)
                if c.sortable { TKIcon(on && sort?.asc == true ? "chevron-up" : "chevron-down", size: 13).foregroundStyle(on ? TK.textPrimary : Color(light: 0x98A19B, dark: 0x5E6662)) }
            }
            .tkFont(.label).foregroundStyle(TK.textTertiary)
            .padding(.horizontal, 16).padding(.vertical, 12).frame(width: width, alignment: c.alignment)
            .contentShape(.rect)
        }
        .buttonStyle(.plain).allowsHitTesting(c.sortable)
        .accessibilityAddTraits(.isHeader)
        .accessibilityValue(Text(on ? (sort?.asc == true ? "Sorted ascending" : "Sorted descending") : ""))
    }
}
