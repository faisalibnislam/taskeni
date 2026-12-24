import SwiftUI

/// `DS.Tag` (src/ds/metadata/Tag.jsx): sm 18 / md 22 tall, tone tint fill and ink.
struct TKTag: View {
    let text: String
    var tone: String? = "gray"
    var size: Size = .md
    var dot = false
    var icon: String?

    enum Size { case sm, md }

    var body: some View {
        let t = TKTint.named(tone)
        HStack(spacing: 4) {
            if dot { Circle().fill(t.dot).frame(width: 6, height: 6) }
            if let icon { TKIcon(icon, size: 12) }
            Text(text).lineLimit(1)
        }
        .tkFont(.control(size == .sm ? 11 : 12))
        .foregroundStyle(t.fg)
        .padding(.horizontal, size == .sm ? 6 : 8)
        .frame(height: size == .sm ? 18 : 22)
        .background(t.bg, in: .rect(cornerRadius: size == .sm ? 3 : 4))
    }
}

/// `DS.PriorityBadge` flag variant (src/ds/metadata/PriorityBadge.jsx).
struct TKPriorityBadge: View {
    let level: TKPriority
    var showLabel = true
    var size: TKTag.Size = .md

    var body: some View {
        HStack(spacing: 4) {
            TKIcon("flag", size: size == .sm ? 12 : 13, strokeWidth: 1.75).foregroundStyle(level.color)
            if showLabel { Text(level == .none ? "No priority" : level.label).foregroundStyle(level.ink) }
        }
        .tkFont(.control(size == .sm ? 11 : 12))
        .padding(.horizontal, showLabel ? 7 : 4)
        .frame(height: size == .sm ? 18 : 22)
        .background(tint, in: .rect(cornerRadius: 4))
    }

    private var tint: Color {
        switch level {
        case .urgent: TK.red50
        case .high: TKTint.peach.bg
        case .medium: Color(light: 0xEAF3F4, dark: 0x162527)
        case .low: TK.leaf50
        case .none: TK.sage150
        }
    }
}

/// `DS.DueDateBadge`: overdue / today / soon / later / done tints.
struct TKDueBadge: View {
    let date: String
    let status: String
    var size: TKTag.Size = .md
    var icon = "calendar"

    var body: some View {
        let (bg, fg): (Color, Color) = switch status {
        case "overdue": (TK.red50, TK.textDanger)
        case "today": (TK.melon50, TK.melon700)
        case "soon": (TK.amber50, TK.amber600)
        case "done": (TK.leaf50, TK.leaf700)
        default: (.clear, TK.textTertiary)
        }
        HStack(spacing: 4) {
            TKIcon(status == "done" ? "circle-check" : icon, size: size == .sm ? 12 : 13)
            Text(date).lineLimit(1)
        }
        .tkFont(.control(size == .sm ? 11 : 12))
        .foregroundStyle(fg)
        .padding(.horizontal, status == "later" ? 0 : 7)
        .frame(height: size == .sm ? 18 : 22)
        .background(bg, in: .rect(cornerRadius: 4))
    }
}

/// `DS.Avatar`: a circle in the person's tint (solid) with dark ink initials, or their photo.
/// `square` is the workspace and profile tile (radius 6).
struct TKAvatar: View {
    let name: String
    var src: String?
    var color: String? = "gray"
    var size: Size = .md
    var ring = false
    var square = false

    enum Size {
        case xs, sm, md, lg, xl
        var px: CGFloat { switch self { case .xs: 20; case .sm: 24; case .md: 28; case .lg: 36; case .xl: 48 } }
        var font: CGFloat { switch self { case .xs: 9; case .sm: 10; case .md: 11; case .lg: 13; case .xl: 17 } }
    }

    static func initials(_ name: String) -> String {
        name.split(whereSeparator: \.isWhitespace).prefix(2).compactMap(\.first).map(String.init).joined().uppercased()
    }

    private var shape: AnyShape { square ? AnyShape(RoundedRectangle(cornerRadius: 6)) : AnyShape(Circle()) }

    var body: some View {
        TKRemoteImage(src: src) {
            // Initials show until the photo has loaded, and stay if it can't.
            ZStack {
                TKTint.named(color).solid
                Text(Self.initials(name))
                    .font(.custom("Geist-Medium", size: size.font, relativeTo: .caption2))
                    .tracking(size.font * 0.02)
                    .foregroundStyle(TKTint.ink)
                    .minimumScaleFactor(0.6).lineLimit(1)
            }
        }
        .frame(width: size.px, height: size.px)
        .clipShape(shape)
        .overlay { if ring { shape.stroke(TK.surfaceDefault, lineWidth: 2).padding(-1) } }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(name))
    }
}

/// `DS.AvatarGroup`: avatars overlapping by 7, the first on top, then "+N".
struct TKAvatarGroup: View {
    let people: [(name: String, avatar: String?, color: String?)]
    var max = 3
    var size: TKAvatar.Size = .sm

    var body: some View {
        HStack(spacing: -7) {
            ForEach(Array(people.prefix(max).enumerated()), id: \.offset) { i, p in
                TKAvatar(name: p.name, src: p.avatar, color: p.color, size: size, ring: people.count > 1).zIndex(Double(max - i))
            }
            if people.count > max {
                Text("+\(people.count - max)")
                    .font(.custom("Geist-Medium", size: 11, relativeTo: .caption2))
                    .foregroundStyle(TK.textSecondary)
                    .padding(.horizontal, 4)
                    .frame(minWidth: size.px, minHeight: size.px)
                    .background(TK.surfaceMuted, in: .rect(cornerRadius: 8))
                    .background(RoundedRectangle(cornerRadius: 10).fill(TK.surfaceDefault).padding(-2))
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(people.map(\.name).joined(separator: ", ")))
    }
}

/// `DS.Checkbox`: sm 15 (radius 2) / md 18 (radius 3), ink when checked.
struct TKCheckbox: View {
    let checked: Bool
    var size: CGFloat = 15
    var label = "Done"
    let toggle: () -> Void

    var body: some View {
        Button(action: toggle) {
            ZStack {
                RoundedRectangle(cornerRadius: size > 15 ? 3 : 2)
                    .fill(checked ? TK.accent : TK.surfaceDefault)
                RoundedRectangle(cornerRadius: size > 15 ? 3 : 2)
                    .strokeBorder(checked ? TK.accent : TK.borderDefault, lineWidth: 1)
                if checked { TKIcon("check", size: size - 6, strokeWidth: 2.25).foregroundStyle(TK.textInverse) }
            }
            .frame(width: size, height: size)
        }
        .buttonStyle(.plain)
        .tkHitSlop()
        .sensoryFeedback(.success, trigger: checked) { _, now in now }
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(checked ? [.isSelected] : [])
    }
}

/// `DS.BoardIcon`: the board's icon in ink on its pastel tile.
struct TKBoardIcon: View {
    let board: Doc
    var size: Size = .md

    enum Size {
        case xs, sm, md, lg, xl
        var tile: CGFloat { switch self { case .xs: 16; case .sm: 20; case .md: 24; case .lg: 32; case .xl: 36 } }
        var icon: CGFloat { switch self { case .xs: 10; case .sm: 12; case .md: 14; case .lg: 17; case .xl: 19 } }
        var radius: CGFloat { switch self { case .xs: 4; case .sm: 5; case .md: 6; case .lg: 7; case .xl: 8 } }
    }

    var body: some View {
        TKIcon(board.str("icon") ?? "columns-3", size: size.icon, strokeWidth: size == .xs || size == .sm ? 1.75 : 1.6).dynamicTypeSize(.large)
            .foregroundStyle(TK.ink)
            .frame(width: size.tile, height: size.tile)
            .background(TKBoardColor.color(stored: board.str("color"), id: board.id), in: .rect(cornerRadius: size.radius))
            .overlay(RoundedRectangle(cornerRadius: size.radius).strokeBorder(Color(hex: 0x1E2120, opacity: 0.1), lineWidth: 1))
            .accessibilityHidden(true)
    }
}

/// `DS.EmptyState`.
struct TKEmptyState: View {
    var icon = "inbox"
    let title: String
    var description: String?
    var big = false
    var action: (label: String, run: () -> Void)?

    var body: some View {
        VStack(spacing: 4) {
            TKIcon(icon, size: big ? 26 : 22, strokeWidth: 1.25)
                .foregroundStyle(Color(light: 0x7D857F, dark: 0x7F8782))
                .frame(width: big ? 60 : 48, height: big ? 60 : 48)
                .background(TK.surfaceMuted, in: .rect(cornerRadius: 7))
                .padding(.bottom, 12)
            Text(title).tkFont((big ? TKType.h3 : TKType.h4).with(tracking: -0.02)).foregroundStyle(TK.textPrimary)
            if let description {
                Text(description).tkFont(.bodySm).foregroundStyle(TK.textSecondary).frame(maxWidth: 320)
            }
            if let action {
                TKButton(action.label, variant: .primary, action: action.run).padding(.top, 16)
            }
        }
        .multilineTextAlignment(.center)
        .padding(.vertical, big ? 56 : 36)
        .padding(.horizontal, big ? 24 : 20)
        .frame(maxWidth: .infinity)
    }
}

/// `DS.SegmentedControl` (src/ds/forms/SegmentedControl.jsx).
struct TKSegmented<Value: Hashable>: View {
    let options: [(value: Value, label: String, icon: String?)]
    @Binding var selection: Value
    var size: Size = .md
    var fullWidth = false

    enum Size { case sm, md }
    @ScaledMetric private var textScale: CGFloat = 1
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        if textSize.isAccessibilitySize {
            // Wider than the page at these sizes: it scrolls sideways.
            ViewThatFits(in: .horizontal) { bar; ScrollView(.horizontal) { bar }.scrollIndicators(.hidden) }
        } else { bar }
    }

    private var bar: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let o = options[i]
                let on = o.value == selection
                Button { withAnimation(TKMotion.fast) { selection = o.value } } label: {
                    HStack(spacing: 8) {
                        if let icon = o.icon { TKIcon(icon, size: size == .md ? 14 : 13) }
                        Text(o.label).lineLimit(1).fixedSize()
                    }
                    .tkFont(.control(size == .md ? 13 : 12))
                    .foregroundStyle(on ? TK.textPrimary : TK.textSecondary)
                    .padding(.horizontal, size == .md ? 12 : 8)
                    .frame(height: (size == .md ? 32 : 28) * max(1, textScale))
                    .frame(maxWidth: fullWidth ? .infinity : nil)
                    .background {
                        if on {
                            RoundedRectangle(cornerRadius: size == .md ? 4 : 3).fill(TK.surfaceDefault).tkShadow(.sm)
                        }
                    }
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(2)
        .background(TK.surfaceMuted, in: .rect(cornerRadius: size == .md ? 6 : 5))
    }
}
