import SwiftUI

/// One choice of a filter: a label, and a board's tile when it is one.
struct FilterOption: Identifiable, Equatable {
    let value: String
    let label: String
    var board: Doc?
    var id: String { value }

    static func boards(_ boards: [Doc]) -> [FilterOption] { boards.map { FilterOption(value: $0.id, label: $0.string("name"), board: $0) } }
}

/// `DS.Select` at size sm (src/ds/forms/Select.jsx): 32 tall, the choice and a chevron, and a panel
/// of options with board tiles, a check on the current one, and a search box for long lists.
struct FilterSelect: View {
    let label: String
    let options: [FilterOption]
    let value: String
    var search: String?
    var width: CGFloat = 170
    let pick: (String) -> Void
    @State private var open = false
    @State private var q = ""

    var body: some View {
        let cur = options.first { $0.value == value } ?? options.first
        Button { q = ""; open = true } label: {
            HStack(spacing: 8) {
                if let b = cur?.board { TKBoardIcon(board: b, size: .xs) }
                Text(cur?.label ?? "").workFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1)
                Spacer(minLength: 0)
                TKIcon("chevron-down", size: 15).foregroundStyle(TK.textTertiary).rotationEffect(.degrees(open ? 180 : 0))
            }
            .modifier(FilterShell(open: open, height: 32))
        }
        .buttonStyle(.plain)
        .frame(width: width)
        .tkHitSlop()
        .accessibilityLabel(Text(label)).accessibilityValue(Text(cur?.label ?? ""))
        .tkPopover(isPresented: $open, width: 248, padding: 0) { panel }
    }

    private var panel: some View {
        let needle = q.trimmingCharacters(in: .whitespaces)
        let shown = needle.isEmpty ? options : options.filter { $0.label.localizedCaseInsensitiveContains(needle) }
        return VStack(spacing: 0) {
            if search != nil || options.count > 12 {
                TKSearchField(placeholder: search ?? "Search", text: $q).padding(8)
                    .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
            }
            VStack(spacing: 1) {
                ForEach(shown) { o in
                    Button { open = false; pick(o.value) } label: {
                        HStack(spacing: 12) {
                            if let b = o.board { TKBoardIcon(board: b, size: .xs) }
                            Text(o.label).workFont(.bodySm).foregroundStyle(TK.textPrimary).frame(maxWidth: .infinity, alignment: .leading)
                            if o.value == value { TKIcon("check", size: 15, strokeWidth: 2).foregroundStyle(TK.accent) }
                        }
                        .padding(.horizontal, 10).frame(minHeight: 44)
                        .background(o.value == value ? TK.surfaceSubtle : .clear, in: .rect(cornerRadius: 4))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(o.value == value ? .isSelected : [])
                }
                if shown.isEmpty {
                    Text("No matches for “\(needle)”").workFont(.bodySm).foregroundStyle(TK.textTertiary)
                        .padding(.vertical, 12).padding(.horizontal, 8).frame(maxWidth: .infinity, alignment: .leading)
                }
            }
            .padding(4)
        }
    }
}

/// `DS.MultiSelect`: at least 36 tall; what's picked shows as chips with an ×, wrapping; the panel is
/// a list of checkboxes.
struct FilterMultiSelect: View {
    let placeholder: String
    let options: [FilterOption]
    @Binding var selection: [String]
    var width: CGFloat = 220
    @State private var open = false

    var body: some View {
        let picked = selection.compactMap { v in options.first { $0.value == v } }
        HStack(spacing: 4) {
            if picked.isEmpty {
                Text(placeholder).workFont(.bodySm).foregroundStyle(TK.textPlaceholder).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
            } else {
                FlowRow(spacing: 4) { ForEach(picked) { chip($0) } }.frame(maxWidth: .infinity, alignment: .leading)
            }
            TKIcon("chevron-down", size: 15).foregroundStyle(TK.textTertiary)
        }
        .modifier(FilterShell(open: open, height: 36, leading: picked.isEmpty ? 12 : 3, trailing: 8, vertical: picked.isEmpty ? 0 : 3))
        .onTapGesture { open = true }
        .frame(width: width)
        .tkHitSlop()
        .accessibilityElement(children: picked.isEmpty ? .ignore : .contain)
        .accessibilityLabel(Text(placeholder)).accessibilityValue(Text(picked.map(\.label).joined(separator: ", ")))
        .accessibilityAddTraits(.isButton).accessibilityAction { open = true }
        .tkPopover(isPresented: $open, width: max(width, 220), padding: 4) {
            VStack(spacing: 0) {
                ForEach(options) { o in
                    let on = selection.contains(o.value)
                    Button { toggle(o.value) } label: {
                        HStack(spacing: 8) {
                            TKCheckbox(checked: on) {}.allowsHitTesting(false)
                            if let b = o.board { TKBoardIcon(board: b, size: .xs) }
                            Text(o.label).workFont(.bodySm).foregroundStyle(TK.textPrimary).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        .padding(.horizontal, 8).frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .ignore).accessibilityLabel(Text(o.label))
                    .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                }
            }
        }
    }

    private func toggle(_ v: String) { if let i = selection.firstIndex(of: v) { selection.remove(at: i) } else { selection.append(v) } }

    private func chip(_ o: FilterOption) -> some View {
        HStack(spacing: 4) {
            if let b = o.board { TKBoardIcon(board: b, size: .xs) }
            Text(o.label).lineLimit(1)
            Button { toggle(o.value) } label: { TKIcon("x", size: 12).foregroundStyle(TK.textTertiary).padding(1) }
                .buttonStyle(.plain).tkHitSlop(32).accessibilityLabel(Text("Remove " + o.label))
        }
        .workControl(.labelSm).foregroundStyle(TK.textPrimary)
        .padding(.leading, 8).padding(.trailing, 4).padding(.vertical, 3)
        .background(TK.surfaceMuted, in: .rect(cornerRadius: 2))
    }
}

private struct FilterShell: ViewModifier {
    let open: Bool
    let height: CGFloat
    var leading: CGFloat = 12
    var trailing: CGFloat = 12
    var vertical: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .padding(.leading, leading + 1).padding(.trailing, trailing + 1).padding(.vertical, vertical)
            .frame(maxWidth: .infinity, minHeight: height)
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(open ? TK.accent : TK.borderDefault, lineWidth: 1))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(open ? TK.focusRing : .clear, lineWidth: 3).padding(-2.5))
            .tkShadow(.xs)
            .contentShape(.rect)
    }
}

/// A kind-of-update chip (Inbox and Activities): 28 tall, filled when on, sharing its line's width.
struct KindChip: View {
    let icon: String
    let label: String
    var count: Int?
    let on: Bool
    var radius: CGFloat = 14
    let tap: () -> Void

    var body: some View {
        Button(action: tap) {
            HStack(spacing: 8) {
                TKIcon(icon, size: 13)
                Text(label).lineLimit(1)
                if let count { Text("\(count)").monospacedDigit().opacity(0.75) }
            }
            .workControl(.labelSm)
            .foregroundStyle(on ? TK.surfaceDefault : TK.textPrimary)
            .padding(.horizontal, 12)
            .frame(maxWidth: .infinity, minHeight: 28)
            .background(on ? TK.textPrimary : TK.surfaceDefault, in: .rect(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(on ? TK.textPrimary : TK.borderDefault, lineWidth: 1))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .tkHitSlop()
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
