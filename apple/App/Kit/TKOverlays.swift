import SwiftUI
import TaskeniKit

// Sheets, dialogs, menus and pickers drawn like the web's (src/ds/overlays, menus, forms). They ride
// on a transparent full-screen cover, so the system draws nothing: our scrim fades in (200ms) and the
// panel settles into place (280ms, ease-out), as the web's tk-anim-scrim and tk-anim-sheet.

private struct TKCoverHost<Panel: View>: ViewModifier {
    @Binding var isPresented: Bool
    let panel: (_ close: @escaping () -> Void) -> Panel
    func body(content: Content) -> some View {
        content
            .fullScreenCover(isPresented: $isPresented) {
                panel { isPresented = false }
                    .presentationBackground(.clear)
            }
            // Keep one source of truth for UIKit's presentation. The panel supplies
            // its own animation, so suppress only the cover's presentation transition.
            .transaction(value: isPresented) { $0.disablesAnimations = true }
    }
}

/// Scrim plus an entrance/exit for whatever panel sits on it. `dismiss` plays the exit, then closes.
private struct TKStage<Panel: View>: View {
    let alignment: Alignment
    let close: () -> Void
    var tapOutside = true
    @ViewBuilder let panel: (_ dismiss: @escaping () -> Void, _ drag: CGFloat, _ setDrag: @escaping (CGFloat) -> Void) -> Panel
    @State private var shown = false
    @State private var drag: CGFloat = 0

    var body: some View {
        ZStack(alignment: alignment) {
            TK.scrim.opacity(shown ? 1 : 0)
                .ignoresSafeArea()
                .onTapGesture { if tapOutside { dismiss() } }
                // The visible close button and accessibility escape dismiss the panel.
                // A full-screen accessibility button would overlap the panel's controls.
                .accessibilityHidden(true)
            if shown {
                panel(dismiss, drag) { drag = $0 }
                    .transition(alignment == .bottom
                        ? .move(edge: .bottom)
                        : .opacity.combined(with: .scale(scale: 0.985)).combined(with: .offset(y: 8)))
            }
        }
        .onAppear { tkWithAnimation(TK.Motion.slowOut) { shown = true } }
    }

    private func dismiss() {
        guard shown else { return }
        // Hand focus back before removing the panel's editing controls.
        UIApplication.shared.sendAction(#selector(UIResponder.resignFirstResponder), to: nil, from: nil, for: nil)
        tkWithAnimation(TK.Motion.normal) { shown = false }
        // The cover swallows taps until it's gone, so close as soon as the (ease-out) exit looks
        // done. At 0.12s the panel was still on its way out and vanished mid-slide.
        DispatchQueue.main.asyncAfter(deadline: .now() + (UIAccessibility.isReduceMotionEnabled ? 0 : 0.19)) { close() }
    }
}

/// The web's sheet on a phone: a panel from the bottom with a grabber, a title and a close button.
/// Drag it down (or tap the scrim) to close.
struct TKSheetPanel<Content: View>: View {
    let title: String?
    let dismiss: () -> Void
    let drag: CGFloat
    let setDrag: (CGFloat) -> Void
    var fitsScrollContent = true
    /// iPad: a centred card (a form sheet), not a strip across the bottom of a wide screen.
    var floating = false
    @ViewBuilder let content: () -> Content
    /// The content's height, and the most it may take: a scroll view inside offers to fill all the
    /// room it's given, which left blank space under short lists. The cap closes that gap.
    @State private var height: CGFloat = 0
    @State private var cap: CGFloat?
    /// A scroll measurement that came before the content's height: applied once the height is in.
    @State private var pendingExtra: CGFloat?

    /// Only ever shrink to short content. Growing past the content let a list with its own height
    /// limit sit centred in a taller frame, with blank space above its search field (Team › Boards);
    /// a list that overflows needs no cap.
    private func fit(_ extra: CGFloat) {
        cap = extra < 0 ? max(88, height + extra) : nil
    }

    var body: some View {
        VStack(spacing: 0) {
            if floating {
                // No grabber on a card that doesn't slide: the close button and the scrim close it.
                Color.clear.frame(height: 12)
            } else {
            // Keep the dismiss gesture off scrolling content and text selection.
            Capsule().fill(TK.border).frame(width: 36, height: 4)
                .frame(maxWidth: .infinity).frame(height: 28)
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 12)
                    .onChanged { v in
                        if v.translation.height > abs(v.translation.width) { setDrag(v.translation.height) }
                    }
                    .onEnded { v in
                        if v.translation.height > 80 || (v.translation.height > 0 && v.predictedEndTranslation.height > 200) { dismiss() }
                        tkWithAnimation(TK.Motion.spring) { setDrag(0) }
                    })
                .accessibilityHidden(true)
            }
            if let title {
                HStack(alignment: .center, spacing: 12) {
                    Text(title).font(TK.Font.h3).foregroundStyle(TK.ink).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    TKIconButton(icon: "x", label: "Close", size: .sm, action: dismiss)
                }
                .padding(.leading, 20)
                .padding(.trailing, 8)
                .padding(.top, 4)
            }
            if fitsScrollContent {
                content()
                    .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { h in
                        height = h
                        if let e = pendingExtra { pendingExtra = nil; fit(e) }
                    }
                    .onScrollGeometryChange(for: CGFloat.self) { g in
                        g.contentSize.height + g.contentInsets.top + g.contentInsets.bottom - g.containerSize.height
                    } action: { _, extra in
                        guard abs(extra) > 0.5 else { return }
                        // The first measurement can arrive before the height: a short list then kept
                        // its full 420pt with blank space under it (Labels, Assignees).
                        guard height > 0 else { pendingExtra = extra; return }
                        fit(extra)
                    }
                    .frame(maxHeight: cap, alignment: .top)
            } else {
                // Forms with their own bounded scroll area control their height. Resizing
                // that area again here creates a feedback loop when inline pickers change.
                content()
            }
        }
        .modifier(TKSheetSurface(floating: floating))
        .offset(y: max(0, drag))
        .accessibilityAction(.escape, dismiss)
    }
}

/// The sheet's white: a bottom strip on a phone, a centred card on iPad.
private struct TKSheetSurface: ViewModifier {
    let floating: Bool

    func body(content: Content) -> some View {
        if floating {
            content
                .padding(.bottom, 8)
                .frame(maxWidth: 520)
                .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                .clipShape(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                .tkShadow(.dialog)
                .padding(24)
        } else {
            content
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
                // The white runs on under the keyboard and the home indicator, so nothing shows
                // through round the keyboard's corners.
                .background {
                    UnevenRoundedRectangle(topLeadingRadius: 14, topTrailingRadius: 14, style: .continuous)
                        .fill(TK.surface)
                        .ignoresSafeArea(.container, edges: .bottom)
                        .ignoresSafeArea(.keyboard, edges: .bottom)
                }
                .tkShadow(.dialog)
        }
    }
}

/// A sheet's stage: from the bottom in compact width, centred in regular width (iPad).
private struct TKSheetStage<Content: View>: View {
    let title: String?
    let close: () -> Void
    var fitsScrollContent = true
    @ViewBuilder let content: () -> Content
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        let floating = hSize == .regular
        TKStage(alignment: floating ? .center : .bottom, close: close) { dismiss, drag, setDrag in
            TKSheetPanel(title: title, dismiss: dismiss, drag: floating ? 0 : drag, setDrag: floating ? { _ in } : setDrag,
                         fitsScrollContent: fitsScrollContent, floating: floating) {
                content().environment(\.tkDismiss, TKDismissAction(dismiss))
            }
        }
    }
}

extension View {
    /// A custom bottom sheet. Put scrolling content in a ScrollView yourself; the panel sizes to it.
    func tkSheet<Content: View>(isPresented: Binding<Bool>, title: String? = nil, fitsScrollContent: Bool = true, @ViewBuilder content: @escaping () -> Content) -> some View {
        modifier(TKCoverHost(isPresented: isPresented) { close in
            TKSheetStage(title: title, close: close, fitsScrollContent: fitsScrollContent, content: content)
        })
    }

    func tkSheet<Item: Identifiable, Content: View>(item: Binding<Item?>, title: ((Item) -> String)? = nil, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        let on = Binding(get: { item.wrappedValue != nil }, set: { if !$0 { item.wrappedValue = nil } })
        return modifier(TKCoverHost(isPresented: on) { close in
            Group {
                if let value = item.wrappedValue {
                    TKSheetStage(title: title?(value), close: close) { content(value) }
                }
            }
        })
    }

    /// Free-form content on a panel: a bottom sheet on a phone, or (centered) a dialog card, as the
    /// web shows New task on wide screens. The content draws its own title and close button.
    @ViewBuilder
    func tkPanel<Content: View>(isPresented: Binding<Bool>, centered: Bool, @ViewBuilder content: @escaping () -> Content) -> some View {
        if centered {
            modifier(TKCoverHost(isPresented: isPresented) { close in
                TKStage(alignment: .center, close: close) { dismiss, _, _ in
                    content()
                        .environment(\.tkDismiss, TKDismissAction(dismiss))
                        .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                        .clipShape(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                        .tkShadow(.dialog)
                        .frame(maxWidth: 560)
                        .padding(24)
                        .accessibilityAction(.escape, dismiss)
                }
            })
        } else {
            tkSheet(isPresented: isPresented, fitsScrollContent: false, content: content)
        }
    }

    /// DS.Dialog with a single OK: errors and notices.
    func tkAlert(_ message: Binding<String?>, title: String = "Something went wrong") -> some View {
        let on = Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })
        let text = message.wrappedValue
        return modifier(TKCoverHost(isPresented: on) { close in
            TKStage(alignment: .center, close: close) { dismiss, _, _ in
                TKDialogPanel(title: title, message: text ?? message.wrappedValue, destructive: false, dismiss: dismiss) {
                    TKButton("OK", variant: .primary, action: dismiss)
                }
            }
        })
    }

    /// DS.Dialog as a confirmation: title, a line, Cancel and the action in a footer.
    func tkConfirm(isPresented: Binding<Bool>, title: String, message: String? = nil, confirmTitle: String, destructive: Bool = false,
                   field: Binding<String>? = nil, fieldPrompt: String = "", action: @escaping () -> Void) -> some View {
        modifier(TKCoverHost(isPresented: isPresented) { close in
            TKStage(alignment: .center, close: close) { dismiss, _, _ in
                TKDialogPanel(title: title, message: message, destructive: destructive, field: field, fieldPrompt: fieldPrompt, dismiss: dismiss) {
                    TKButton("Cancel", variant: .subtle, action: dismiss)
                    TKButton(confirmTitle, variant: destructive ? .destructive : .primary) {
                        dismiss()
                        action()
                    }
                }
            }
        })
    }
}

/// The closing action of the sheet or dialog a view is in (plays the exit animation).
struct TKDismissAction {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
    func callAsFunction() { run() }
}

extension EnvironmentValues {
    @Entry var tkDismiss = TKDismissAction {}
}

/// DS.Dialog's look: 8pt corners, title in h3, a subtle footer strip with the buttons.
struct TKDialogPanel<Footer: View>: View {
    let title: String
    var message: String?
    var destructive = false
    /// An input under the message (type the name to delete, a 6-digit code).
    var field: Binding<String>? = nil
    var fieldPrompt = ""
    let dismiss: () -> Void
    @ViewBuilder let footer: () -> Footer
    @FocusState private var focused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(title).font(TK.Font.h3).foregroundStyle(destructive ? TK.danger : TK.ink).accessibilityAddTraits(.isHeader)
                    if let message { Text(message).font(TK.Font.bodySm).foregroundStyle(TK.ink2).fixedSize(horizontal: false, vertical: true) }
                    if let field {
                        TextField("", text: field, prompt: Text(fieldPrompt).foregroundStyle(TK.placeholder))
                            .font(TK.Font.body)
                            .foregroundStyle(TK.ink)
                            .focused($focused)
                            .autocorrectionDisabled()
                            .padding(.horizontal, 12)
                            .frame(minHeight: 40)
                            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
                            .overlay(RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(focused ? TK.focus : TK.border))
                            .padding(.top, 8)
                            .onAppear { DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { focused = true } }
                    }
                }
                Spacer(minLength: 0)
                TKIconButton(icon: "x", label: "Close", size: .sm, action: dismiss).padding(.top, -12).padding(.trailing, -12)
            }
            .padding(.horizontal, 20)
            .padding(.top, 20)
            HStack(spacing: 8) { Spacer(minLength: 0); footer() }
                .padding(.horizontal, 16)
                .padding(.vertical, 16)
                .background(TK.subtle)
                .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                .padding(.top, 20)
        }
        .background(TK.surface)
        .clipShape(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
        .tkShadow(.dialog)
        .frame(maxWidth: 420)
        .padding(.horizontal, 20)
        .accessibilityAction(.escape, dismiss)
    }
}

// MARK: - Menus and pickers (presented in a tkSheet)

/// One row of a web menu (DS.DropdownMenu item): icon, label, optional detail, check or danger tone.
struct TKMenuRow: View {
    var icon: String? = nil
    let title: String
    var detail: String? = nil
    /// Short text at the right (a chat's last update time).
    var trailing: String? = nil
    var checked = false
    var danger = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let icon { TKIcon(icon, size: 16).foregroundStyle(danger ? TK.danger : TK.ink2).frame(width: 22) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(TK.Font.body).foregroundStyle(danger ? TK.danger : TK.ink)
                    if let detail { Text(detail).font(TK.Font.meta).foregroundStyle(TK.ink3) }
                }
                Spacer(minLength: 8)
                if let trailing { Text(trailing).font(TK.Font.meta).monospacedDigit().foregroundStyle(TK.ink3).fixedSize() }
                if checked { TKIcon("check", size: 16).foregroundStyle(TK.ink) }
            }
            // Room to breathe: 52pt rows with a little padding, so two-line rows don't touch.
            .padding(.horizontal, 12)
            .padding(.vertical, 4)
            .frame(minHeight: 50)
            .contentShape(Rectangle())
        }
        .buttonStyle(TKRowPressStyle())
        .accessibilityAddTraits(checked ? .isSelected : [])
    }
}

/// Pressed rows darken like the web's hovered menu items.
struct TKRowPressStyle: ButtonStyle {
    var radius: CGFloat = TK.R.lg
    func makeBody(configuration: Configuration) -> some View {
        TKHover { hovered in
            configuration.label
                .background(configuration.isPressed || hovered ? TK.hover : .clear, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
        }
    }
}

/// A person to pick (DS.Select with people).
struct TKPickPerson: Identifiable, Hashable {
    let id: String
    let name: String
    var color: String = "gray"
    var avatar: String? = nil
    var detail: String? = nil
}

/// Searchable people list for a sheet: tap one to pick it.
struct TKPersonPicker: View {
    let people: [TKPickPerson]
    var selected: Set<String> = []
    let pick: (TKPickPerson) -> Void
    @State private var query = ""
    @Environment(\.tkDismiss) private var dismiss

    private var shown: [TKPickPerson] {
        let words = query.lowercased().split(separator: " ")
        return people.filter { p in words.allSatisfy { p.name.lowercased().contains($0) } }
    }

    var body: some View {
        VStack(spacing: 8) {
            TKSearchField(placeholder: "Search people", text: $query).padding(.horizontal, 16).padding(.top, 8)
            ScrollView {
                LazyVStack(spacing: 0) {
                    ForEach(shown) { p in
                        Button {
                            Haptics.select()
                            dismiss()
                            pick(p)
                        } label: {
                            HStack(spacing: 12) {
                                Avatar(name: p.name, color: p.color, image: p.avatar, size: 28)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(p.name).font(TK.Font.body).foregroundStyle(TK.ink).lineLimit(1)
                                    if let d = p.detail { Text(d).font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1) }
                                }
                                Spacer(minLength: 8)
                                if selected.contains(p.id) { TKIcon("check", size: 16).foregroundStyle(TK.ink) }
                            }
                            .padding(.horizontal, 12)
                            .frame(minHeight: 48)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(TKRowPressStyle())
                    }
                    if shown.isEmpty { TKEmptyState(icon: "users", title: "No one matches") }
                }
                .padding(.horizontal, 8)
                .padding(.bottom, 16)
            }
            .frame(maxHeight: 420)
        }
    }
}

/// DS.DatePicker for a phone: quick picks and a month grid (weeks start on Monday, as on the web).
struct TKDatePicker: View {
    let today: String
    var selected: String? = nil
    let pick: (String) -> Void
    @State private var month: Date = .now
    @Environment(\.tkDismiss) private var dismiss

    private static var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        c.firstWeekday = 2
        return c
    }

    var body: some View {
        let cal = Self.utc
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                quick("Today", today)
                quick("Tomorrow", DueText.add(1, to: today))
                quick("Next week", DueText.nextWeek(from: today))
            }
            HStack {
                Text(month.formatted(Date.FormatStyle(timeZone: cal.timeZone).month(.wide).year()))
                    .font(TK.Font.bodyMedium).foregroundStyle(TK.ink)
                Spacer()
                TKIconButton(icon: "chevron-left", label: "Previous month", size: .sm) { shift(-1) }
                TKIconButton(icon: "chevron-right", label: "Next month", size: .sm) { shift(1) }
            }
            let days = grid(cal)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 2) {
                ForEach(["M", "T", "W", "T", "F", "S", "S"].indices, id: \.self) { i in
                    Text(["M", "T", "W", "T", "F", "S", "S"][i]).font(TK.Font.meta).foregroundStyle(TK.ink3).frame(height: 24).accessibilityHidden(true)
                }
                ForEach(days.indices, id: \.self) { i in
                    if let iso = days[i] { cell(iso) } else { Color.clear.frame(height: 40) }
                }
            }
        }
        .padding(16)
        .onAppear { month = DueText.date(selected ?? today) ?? .now }
    }

    private func quick(_ label: String, _ iso: String) -> some View {
        TKButton(label, variant: .secondary, size: .sm) { choose(iso) }
    }

    private func cell(_ iso: String) -> some View {
        let on = iso == selected
        let isToday = iso == today
        return Button { choose(iso) } label: {
            Text(String(Int(iso.suffix(2)) ?? 0))
                .font((on ? TK.Font.bodyMedium : TK.Font.body)).monospacedDigit()
                .foregroundStyle(on ? TK.onAccent : TK.ink)
                .frame(maxWidth: .infinity, minHeight: 40)
                .background(on ? TK.accent : .clear, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
                .overlay { if isToday && !on { RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.highlight, lineWidth: 1.5) } }
                .contentShape(Rectangle())
        }
        .buttonStyle(TKRowPressStyle())
        .accessibilityLabel(DueText.date(iso).map { $0.formatted(Date.FormatStyle(timeZone: TimeZone(identifier: "UTC")!).weekday(.wide).month(.wide).day()) } ?? iso)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func choose(_ iso: String) {
        Haptics.select()
        dismiss()
        pick(iso)
    }

    private func shift(_ n: Int) {
        if let d = Self.utc.date(byAdding: .month, value: n, to: month) { month = d }
    }

    /// Leading blanks, then every day of the shown month as "YYYY-MM-DD".
    private func grid(_ cal: Calendar) -> [String?] {
        guard let start = cal.date(from: cal.dateComponents([.year, .month], from: month)),
              let range = cal.range(of: .day, in: .month, for: start) else { return [] }
        let lead = (cal.component(.weekday, from: start) + 5) % 7
        return Array(repeating: nil, count: lead) + range.map { day in
            DueText.string(cal.date(byAdding: .day, value: day - 1, to: start)!)
        }
    }
}
