import SwiftUI
import TaskeniKit

// Sheets and dialogs are the system's (iOS 26): sheets with detents, the system close button and
// Liquid Glass; confirmations and notices as alerts. The `tk…` modifiers keep their old call sites:
// content still closes itself with `\.tkDismiss`.

/// A sheet's content in its own navigation bar: the title inline, the system close button.
private struct TKNativeSheet<Body: View>: View {
    let title: String?
    let close: () -> Void
    /// Forms and editors open full height; menus and pickers at half height, pulled up for more.
    var tall = false
    @ViewBuilder let content: () -> Body
    @Environment(\.horizontalSizeClass) private var hSize
    /// The content has unsaved typing (`tkSheetDirty`): closing asks first, and the sheet can't be
    /// swiped away.
    @State private var dirty = false
    @State private var confirmDiscard = false

    var body: some View {
        NavigationStack {
            content()
                .environment(\.tkDismiss, TKDismissAction(close))
                .onPreferenceChange(TKSheetDirtyKey.self) { dirty = $0 }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .navigationTitle(title ?? "")
                .toolbarTitleDisplayMode(.inline)
                .toolbarVisibility(title == nil ? .hidden : .automatic, for: .navigationBar)
                .toolbar {
                    if title != nil {
                        ToolbarItem(placement: .cancellationAction) {
                            Button(role: .close) { if dirty { confirmDiscard = true } else { close() } }
                                .accessibilityLabel("Close")
                                .confirmationDialog("Discard changes?", isPresented: $confirmDiscard, titleVisibility: .visible) {
                                    Button("Discard changes", role: .destructive, action: close)
                                    Button("Keep editing", role: .cancel) {}
                                }
                        }
                    }
                }
        }
        .interactiveDismissDisabled(dirty)
        .presentationDetents(hSize == .regular ? [] : tall ? [.large] : [.medium, .large])
        .presentationDragIndicator(tall || hSize == .regular ? .hidden : .visible)
        // iPad: a form sheet sized to its content, not a strip across a wide screen.
        .presentationSizing(.form.fitted(horizontal: false, vertical: true))
        // The web's dialog corner (8), not iOS 26's.
        .presentationCornerRadius(TK.R.dialog)
    }
}

extension View {
    /// A system sheet: the title in its bar with a close button, at half height on iPhone (pull up
    /// for more), a fitted form sheet on iPad. `fitsScrollContent: false` marks a form: full height.
    func tkSheet<Content: View>(isPresented: Binding<Bool>, title: String? = nil, fitsScrollContent: Bool = true, @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented) {
            TKNativeSheet(title: title, close: { isPresented.wrappedValue = false }, tall: !fitsScrollContent, content: content)
        }
    }

    func tkSheet<Item: Identifiable, Content: View>(item: Binding<Item?>, title: ((Item) -> String)? = nil, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        sheet(item: item) { value in
            TKNativeSheet(title: title?(value), close: { item.wrappedValue = nil }) { content(value) }
        }
    }

    /// Free-form content that draws its own title and close button (Quick add): a system sheet,
    /// at half height on iPhone with room to grow, a form sheet on iPad.
    /// `zoom`: the toolbar button it was opened from, to grow out of (see `tkSheetZoomDestination`).
    func tkPanel<Content: View>(isPresented: Binding<Bool>, centered: Bool, zoom: (source: String, ns: Namespace.ID)? = nil,
                                onDismiss: (() -> Void)? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented, onDismiss: onDismiss) {
            content()
                .environment(\.tkDismiss, TKDismissAction { isPresented.wrappedValue = false })
                // iPad (`centered`): a form sheet as tall as its content. Detents there turned it
                // into a full-height page sheet with a gap above the buttons.
                .presentationDetents(centered ? [] : [.medium, .large])
                .presentationDragIndicator(centered ? .hidden : .visible)
                .presentationSizing(.form.fitted(horizontal: false, vertical: true))
                .presentationCornerRadius(TK.R.dialog)
                // Outermost, as the zoom requires.
                .tkSheetZoomDestination(zoom?.source, in: zoom?.ns)
        }
    }

    /// A notice with a single OK (errors).
    func tkAlert(_ message: Binding<String?>, title: String = "Something went wrong") -> some View {
        let on = Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })
        return alert(title, isPresented: on) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
    }

    /// A confirmation as a system alert: title, a line, Cancel and the action (red when it
    /// destroys something). `field` adds a text field (type the name to delete, a code).
    func tkConfirm(isPresented: Binding<Bool>, title: String, message: String? = nil, confirmTitle: String, destructive: Bool = false,
                   field: Binding<String>? = nil, fieldPrompt: String = "", action: @escaping () -> Void) -> some View {
        alert(title, isPresented: isPresented) {
            if let field {
                TextField(fieldPrompt, text: field)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
            }
            Button("Cancel", role: .cancel) {}
            Button(confirmTitle, role: destructive ? .destructive : nil, action: action)
        } message: {
            if let message { Text(message) }
        }
    }
}

/// Whether a sheet's content has unsaved typing.
struct TKSheetDirtyKey: PreferenceKey {
    static let defaultValue = false
    static func reduce(value: inout Bool, nextValue: () -> Bool) { value = value || nextValue() }
}

extension View {
    /// Marks a sheet's content as having unsaved changes: its close button asks before discarding
    /// them, and a swipe down doesn't close it.
    func tkSheetDirty(_ dirty: Bool) -> some View { preference(key: TKSheetDirtyKey.self, value: dirty) }
}

/// The closing action of the sheet a view is in.
///
/// Equal to any other: a sheet's body makes a new closure on every pass, but every one of them
/// closes the same sheet, so readers (each row of a picker) shouldn't redraw because of it.
struct TKDismissAction: Equatable {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
    func callAsFunction() { run() }
    static func == (_: TKDismissAction, _: TKDismissAction) -> Bool { true }
}

extension EnvironmentValues {
    // A no-op outside a sheet; every value compares equal, so the default being rebuilt is harmless.
    @Entry var tkDismiss = TKDismissAction {}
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

/// Pressed rows darken like the web's hovered menu items (corner 4, the web's menu item).
struct TKRowPressStyle: ButtonStyle {
    var radius: CGFloat = TK.R.menuItem
    func makeBody(configuration: Configuration) -> some View {
        TKHover { hovered in
            // Only the fill animates, so an animation the tap starts in the row (a star's swap)
            // keeps its own curve.
            configuration.label
                .animation(TK.Motion.highlight(configuration.isPressed)) {
                    $0.background(configuration.isPressed || hovered ? TK.hover : .clear, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
                }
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
                // Keyed by date (blanks by their place), so a new month's days are new cells.
                ForEach(days.enumerated().map { (id: $0.element ?? "blank-\($0.offset)", day: $0.element) }, id: \.id) { item in
                    if let iso = item.day { cell(iso) } else { Color.clear.frame(height: 40) }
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
                .background(on ? TK.accent : .clear, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                .overlay { if isToday && !on { RoundedRectangle(cornerRadius: TK.R.md, style: .continuous).strokeBorder(TK.highlight, lineWidth: 1.5) } }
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
