import SwiftUI

/// DS.Tabs: underlined tabs with an optional count, scrolling sideways when they don't fit.
struct TKTabs<Value: Hashable>: View {
    struct Item {
        let value: Value
        let label: String
        var count: Int? = nil
    }
    let items: [Item]
    @Binding var selection: Value
    /// Leading and trailing room inside the scrolling row (pages with wider margins than 16).
    var inset: CGFloat = 0
    @Namespace private var line
    /// As in TKSegmented (same spring): only the underline animates; the page below swaps at once.
    @State private var lineAt: Value?

    var body: some View {
        let shown = lineAt ?? selection
        ScrollView(.horizontal) {
            HStack(spacing: 2) {
                ForEach(items, id: \.value) { it in
                    let on = it.value == shown
                    Button {
                        guard it.value != selection else { return }
                        tkWithAnimation(TK.Motion.spring) { lineAt = it.value }
                        var t = Transaction()
                        t.disablesAnimations = true
                        withTransaction(t) { selection = it.value }
                    } label: {
                        HStack(spacing: 8) {
                            Text(it.label).font(TK.Font.bodyMedium).lineLimit(1)
                            if let n = it.count, n > 0 {
                                Text("\(n)")
                                    .font(TK.Font.caption.monospacedDigit())
                                    .foregroundStyle(on ? TK.ink : TK.ink3)
                                    .padding(.horizontal, 4)
                                    .frame(minWidth: 18, minHeight: 16)
                                    .background(on ? TK.accentSubtle : TK.muted, in: RoundedRectangle(cornerRadius: TK.R.sm, style: .continuous))
                            }
                        }
                        .foregroundStyle(on ? TK.ink : TK.ink3)
                        .padding(.horizontal, 12)
                        .padding(.top, 4)
                        .padding(.bottom, 12)
                        .overlay(alignment: .bottom) {
                            if on {
                                RoundedRectangle(cornerRadius: 1).fill(TK.accent).frame(height: 2).padding(.horizontal, 4)
                                    .matchedGeometryEffect(id: "line", in: line)
                            }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(it.label + ((it.count ?? 0) > 0 ? ", \(it.count!)" : ""))
                    .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
                }
            }
            .padding(.horizontal, inset)
        }
        .scrollIndicators(.hidden)
        .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1).allowsHitTesting(false) }
        .tkEdgeFade()
        .onChange(of: selection) { _, v in
            if lineAt != v { tkWithAnimation(TK.Motion.spring) { lineAt = v } }
        }
    }
}

/// A filter pill (the Inbox's kinds, the Activities kinds): pressed is ink with white text.
struct TKChip: View {
    let label: String
    var icon: String? = nil
    var count: Int? = nil
    let on: Bool
    let action: () -> Void
    @Environment(\.horizontalSizeClass) private var hSize
    private var phone: Bool { hSize == .compact }

    var body: some View {
        Button {
            action()
        } label: {
            HStack(spacing: 8) {
                if let icon { TKIcon(icon, size: 13) }
                Text(label).lineLimit(1)
                if let count { Text("\(count)").monospacedDigit().opacity(0.75) }
            }
            .font(phone ? TK.Font.bodyMedium : TK.Font.labelSm)
            .environment(\.tkIconWeight, 1.75)
            .foregroundStyle(on ? TK.onAccent : TK.ink)
            .padding(.horizontal, phone ? 14 : 10)
            // 44pt on iPhone, the same as the buttons, fields and segmented controls around it.
            .frame(minHeight: phone ? 44 : 30)
            .background(on ? TK.accent : TK.surface, in: Capsule())
            .overlay { Capsule().strokeBorder(on ? TK.accent : TK.border) }
            .contentShape(Capsule())
        }
        .buttonStyle(TKPressStyle())
        .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
    }
}

/// A small switch with its label (DS.Switch size sm).
struct TKSwitch: View {
    let label: String
    @Binding var on: Bool
    /// Only the knob animates; what the switch controls changes at once.
    @State private var knob: Bool?

    var body: some View {
        let shown = knob ?? on
        Button {
            Haptics.select()
            tkWithAnimation(TK.Motion.spring) { knob = !on }
            on.toggle()
        } label: {
            HStack(spacing: 8) {
                Capsule()
                    .fill(shown ? TK.accent : TK.stateNeutral)
                    .frame(width: 30, height: 18)
                    .overlay(alignment: shown ? .trailing : .leading) {
                        Circle().fill(TK.surface).frame(width: 14, height: 14).padding(2).tkShadow(.xs)
                    }
                Text(label).font(TK.Font.label).foregroundStyle(TK.ink)
            }
            .frame(minHeight: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(label)
        .accessibilityValue(on ? "On" : "Off")
        .accessibilityAddTraits(.isToggle)
        .onChange(of: on) { _, v in if knob != v { knob = v } }
    }
}

/// A board's coloured tile from a hex and icon (the web's BoardIcon), when only those are known.
struct TKBoardTile: View {
    let id: String
    let icon: String?
    let colorHex: String?
    var size: CGFloat = 28

    var body: some View {
        BoardTile(id: id, icon: icon ?? "columns-3", colorHex: colorHex, size: size)
    }
}
