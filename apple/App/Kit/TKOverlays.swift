import SwiftUI
import TaskeniKit

// Sheets, dialogs and confirmations, on the system's presentations: sheets size to their content
// (and grow to full height when they need it), with the grabber, interactive dismissal, scroll
// handoff and keyboard avoidance the system gives; dialogs are system alerts. The content inside
// stays Taskeni's (menus, pickers, forms below).

/// A sheet's body: an optional title row with Close, then the content, scrolling when it outgrows
/// the screen. The sheet is as tall as the content.
private struct TKSheetBody<Content: View>: View {
    let title: String?
    let close: () -> Void
    @ViewBuilder let content: () -> Content
    @State private var height: CGFloat = 320

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let title {
                    HStack(alignment: .firstTextBaseline, spacing: 12) {
                        Text(title)
                            .font(TK.Font.headline)
                            .foregroundStyle(TK.ink)
                            .lineLimit(2)
                            .accessibilityAddTraits(.isHeader)
                        Spacer(minLength: 0)
                        Button(action: close) {
                            Image(systemName: "xmark")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(TK.ink2)
                                .frame(width: 30, height: 30)
                                .background(TK.muted, in: Circle())
                                .frame(width: 44, height: 44)
                                .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel("Close")
                    }
                    .padding(.leading, 20)
                    .padding(.trailing, 8)
                    .padding(.top, 14)
                }
                content()
                    .environment(\.tkDismiss, TKDismissAction(close))
            }
            .padding(.top, title == nil ? 8 : 0)
            .padding(.bottom, 8)
            .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { height = $0 }
        }
        .scrollBounceBehavior(.basedOnSize)
        .presentationDetents([.height(height + 24), .large])
        .presentationDragIndicator(.visible)
        .presentationBackground(TK.surface)
        .presentationSizing(.form.fitted(horizontal: false, vertical: true))
    }
}

/// Chains a presentation after the sheet that's closing: the next one appears once the system
/// has finished dismissing (a sheet's onDismiss), never on a guessed delay. If no sheet was
/// open, it runs on the next turn.
@MainActor
enum TKPresentation {
    private static var pending: (() -> Void)?

    static func afterDismiss(_ next: @escaping () -> Void) {
        pending = next
        // Nothing dismissing (a menu, not a sheet): don't wait for an onDismiss that won't come.
        Task { @MainActor in
            try? await Task.sleep(for: .milliseconds(700))
            if let p = pending { pending = nil; p() }
        }
    }

    static func didDismiss() {
        guard let p = pending else { return }
        pending = nil
        p()
    }
}

extension View {
    /// A sheet with a title and Close, as tall as its content.
    func tkSheet<Content: View>(isPresented: Binding<Bool>, title: String? = nil, @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented, onDismiss: TKPresentation.didDismiss) {
            TKSheetBody(title: title, close: { isPresented.wrappedValue = false }, content: content)
        }
    }

    func tkSheet<Item: Identifiable, Content: View>(item: Binding<Item?>, title: ((Item) -> String)? = nil, @ViewBuilder content: @escaping (Item) -> Content) -> some View {
        sheet(item: item, onDismiss: TKPresentation.didDismiss) { value in
            TKSheetBody(title: title?(value), close: { item.wrappedValue = nil }) { content(value) }
        }
    }

    /// Free-form content that draws its own title and close button, in a sheet sized to it.
    func tkPanel<Content: View>(isPresented: Binding<Bool>, centered: Bool, @ViewBuilder content: @escaping () -> Content) -> some View {
        sheet(isPresented: isPresented, onDismiss: TKPresentation.didDismiss) {
            TKSheetBody(title: nil, close: { isPresented.wrappedValue = false }, content: content)
        }
    }

    /// A system alert with a single OK: errors and notices.
    func tkAlert(_ message: Binding<String?>, title: String = "Something went wrong") -> some View {
        let on = Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })
        let text = message.wrappedValue
        return alert(title, isPresented: on) {
            Button("OK", role: .cancel) {}
        } message: {
            if let text { Text(text) }
        }
    }

    /// A system confirmation: title, a line, Cancel and the action (with an optional field, such as
    /// typing a name to delete). Destructive actions are marked so the system shows them in red.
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

/// The closing action of the sheet or dialog a view is in.
struct TKDismissAction {
    let run: () -> Void
    init(_ run: @escaping () -> Void) { self.run = run }
    func callAsFunction() { run() }
}

extension EnvironmentValues {
    @Entry var tkDismiss = TKDismissAction {}
}

// MARK: - Menus and pickers (presented in a tkSheet)

/// One row of a web menu (DS.DropdownMenu item): icon, label, optional detail, check or danger tone.
struct TKMenuRow: View {
    var icon: String? = nil
    let title: String
    var detail: String? = nil
    var checked = false
    var danger = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                if let icon { TKIcon(icon, size: 16).foregroundStyle(danger ? TK.danger : TK.ink2).frame(width: 22) }
                VStack(alignment: .leading, spacing: 3) {
                    Text(title).font(TK.Font.of(14, .regular, .subheadline)).foregroundStyle(danger ? TK.danger : TK.ink)
                    if let detail { Text(detail).font(TK.Font.meta).foregroundStyle(TK.ink3) }
                }
                Spacer(minLength: 8)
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
                            HStack(spacing: 10) {
                                Avatar(name: p.name, color: p.color, image: p.avatar, size: 28)
                                VStack(alignment: .leading, spacing: 1) {
                                    Text(p.name).font(TK.Font.of(14, .regular, .subheadline)).foregroundStyle(TK.ink).lineLimit(1)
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
            HStack(spacing: 6) {
                quick("Today", today)
                quick("Tomorrow", DueText.add(1, to: today))
                quick("Next week", DueText.nextWeek(from: today))
            }
            HStack {
                Text(month.formatted(Date.FormatStyle(timeZone: cal.timeZone).month(.wide).year()))
                    .font(TK.Font.of(14, .medium, .subheadline)).foregroundStyle(TK.ink)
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
                .font(TK.Font.of(14, on ? .medium : .regular, .subheadline)).monospacedDigit()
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
