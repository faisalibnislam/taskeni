import SwiftUI
import TaskeniKit

// Pages, cards, empty states and toasts. System shapes and spacing; Taskeni's colours.

enum Metrics {
    /// Cards on a page: the same radius as an inset-grouped list's sections, so cards and lists
    /// read as one family. Things inside a card use `ConcentricRectangle`.
    static let cardRadius: CGFloat = 26
    /// The page's side margin outside lists (lists use their own).
    static let pageMargin: CGFloat = 16
    /// The smallest comfortable touch target.
    static let touch: CGFloat = 44
    /// The widest a page's scope control grows (Active/Archived, a period, a board's view).
    static let scopeBarWidth: CGFloat = 520
    /// How far a section header sits in from the cards' edge: the inset-grouped list's header
    /// inset, so headers on card pages line up with headers on list pages.
    static let sectionHeaderInset: CGFloat = 20
}

/// Metadata joined into one line ("Designer · Admin · 78% on time"): short items never break
/// inside, so a wrapping line breaks between items. Items that are already "a · b" lists are split
/// first; an item too long to keep whole (over `keepWhole` characters) wraps normally.
enum MetaLine {
    static let keepWhole = 24

    static func join(_ items: [String?]) -> String {
        items.compactMap { $0 }
            .flatMap { $0.components(separatedBy: " · ") }
            .map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }
            .map { $0.count <= keepWhole ? $0.replacingOccurrences(of: " ", with: "\u{00A0}") : $0 }
            .joined(separator: " · ")
    }
}

extension View {
    /// A grouped list or form on Taskeni's page colour, with cells on its surface colour.
    func groupedPage() -> some View {
        scrollContentBackground(.hidden)
            .background(Palette.background)
    }

    /// A cell's background in a grouped list (use on rows of a `groupedPage` list).
    func cellBackground() -> some View {
        listRowBackground(Palette.surface)
    }

    /// A card: content on the surface colour in a continuous rounded rectangle, with inner shapes
    /// concentric to it.
    func card(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            .containerShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
    }
}

/// Every card's heading (Home, Team, a person's page, Reports, Analytics): a Title Case title in
/// the system's headline style, an optional icon, an optional "About this card" popover, an
/// optional note under it, and a trailing control. When the control doesn't fit beside the title
/// (long titles, accessibility sizes) it moves under it.
struct CardHeader<Trailing: View>: View {
    let title: String
    var icon: String? = nil
    var note: String? = nil
    var info: String? = nil
    @ViewBuilder var trailing: Trailing
    @State private var showsInfo = false

    init(_ title: String, icon: String? = nil, note: String? = nil, info: String? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.icon = icon
        self.note = note
        self.info = info
        self.trailing = trailing()
    }

    var body: some View {
        ViewThatFits(in: .horizontal) {
            HStack(alignment: .center, spacing: 8) {
                heading
                Spacer(minLength: 8)
                trailing
            }
            VStack(alignment: .leading, spacing: 8) {
                heading
                trailing
            }
        }
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 2) {
                Label {
                    Text(title).font(.headline).foregroundStyle(Palette.ink)
                } icon: {
                    if let icon { Icon(icon, size: 18, relativeTo: .headline).foregroundStyle(Palette.secondary) }
                }
                .labelStyle(CardHeaderLabelStyle(hasIcon: icon != nil))
                .accessibilityAddTraits(.isHeader)
                if let info {
                    Button { showsInfo = true } label: {
                        Icon("info", size: 16, relativeTo: .headline)
                            .foregroundStyle(Palette.secondary)
                            .frame(minWidth: Metrics.touch, minHeight: Metrics.touch)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(localized: "About \(title)"))
                    .popover(isPresented: $showsInfo) {
                        Text(info)
                            .font(.subheadline)
                            .foregroundStyle(Palette.ink)
                            .fixedSize(horizontal: false, vertical: true)
                            .padding()
                            .frame(idealWidth: 300)
                            .presentationCompactAdaptation(.popover)
                    }
                    .padding(.vertical, -12)
                }
            }
            if let note {
                Text(note).font(.footnote).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A title alone when there's no icon (a plain `Label` keeps an empty icon slot).
private struct CardHeaderLabelStyle: LabelStyle {
    let hasIcon: Bool
    func makeBody(configuration: Configuration) -> some View {
        if hasIcon {
            Label(configuration)
        } else {
            configuration.title
        }
    }
}

/// A heading above cards on a page of cards (Team's "People"): indented like an inset-grouped
/// list's section header, so card pages and list pages line up.
struct PageSectionHeader: View {
    let title: String
    var note: String? = nil

    init(_ title: String, note: String? = nil) {
        self.title = title
        self.note = note
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title).font(.headline).foregroundStyle(Palette.ink).accessibilityAddTraits(.isHeader)
            if let note {
                Text(note).font(.footnote).foregroundStyle(Palette.secondary).fixedSize(horizontal: false, vertical: true)
            }
        }
        .padding(.horizontal, Metrics.sectionHeaderInset)
    }
}

// MARK: - Page scope bar

extension View {
    /// The page's scope control (Active or Archived, a period, a section, a board's view) in a bar
    /// under the navigation bar and its search field: the system's large control size (48pt for a
    /// segmented control), centred and capped at `Metrics.scopeBarWidth` so it never stretches
    /// across an iPad, with the page's side margin. Content scrolls under it with the system's
    /// scroll edge effect.
    ///
    /// `fullWidth` is for content that runs edge to edge and brings its own margins (Inbox's
    /// scrolling chips). With `shown` false the bar takes no room at all.
    func pageScopeBar<Bar: View>(shown: Bool = true, fullWidth: Bool = false, @ViewBuilder _ bar: () -> Bar) -> some View {
        safeAreaBar(edge: .top) {
            if shown {
                PageScopeBarLayout(fullWidth: fullWidth, content: bar())
            }
        }
    }
}

private struct PageScopeBarLayout<Content: View>: View {
    let fullWidth: Bool
    let content: Content

    var body: some View {
        Group {
            if fullWidth {
                content
            } else {
                content
                    .frame(maxWidth: Metrics.scopeBarWidth)
                    .padding(.horizontal, Metrics.pageMargin)
                    .frame(maxWidth: .infinity)
            }
        }
        .controlSize(.large)
        .padding(.top, 4)
        .padding(.bottom, 10)
    }
}

// MARK: - Card actions

/// A card's secondary action ("Catch Me Up", "Brief Me", "CSV", "See All"): the system's bordered
/// capsule at the regular size, so every card action in the app has one shape and height. At
/// accessibility sizes, where a title can wrap, the capsule becomes a rounded rectangle (a capsule
/// around two lines turns into a blob).
struct CardActionButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CardActionButton(configuration: configuration)
    }
}

private struct CardActionButton: View {
    let configuration: PrimitiveButtonStyleConfiguration
    @Environment(\.dynamicTypeSize) private var type

    var body: some View {
        Button(configuration)
            .buttonStyle(.bordered)
            .buttonBorderShape(type.isAccessibilitySize ? .roundedRectangle(radius: 18) : .capsule)
            .controlSize(.regular)
    }
}

extension PrimitiveButtonStyle where Self == CardActionButtonStyle {
    /// A card's secondary action: bordered capsule, regular size.
    static var cardAction: CardActionButtonStyle { CardActionButtonStyle() }
}

/// An action that asks Keni AI ("Catch Me Up", "Brief Me", "Summarise with Keni AI"): Keni's mark
/// and the title in the card action style, with a spinner and a busy title while it works.
struct KeniActionButton: View {
    let title: LocalizedStringKey
    var busyTitle: LocalizedStringKey? = nil
    var busy = false
    let action: () -> Void
    @ScaledMetric(relativeTo: .body) private var markSize: CGFloat = 18

    init(_ title: LocalizedStringKey, busyTitle: LocalizedStringKey? = nil, busy: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.busyTitle = busyTitle
        self.busy = busy
        self.action = action
    }

    var body: some View {
        Button(action: action) {
            Label {
                Text(busy ? (busyTitle ?? title) : title)
            } icon: {
                if busy {
                    ProgressView().controlSize(.small)
                } else {
                    KeniMark(size: min(markSize, 36))
                }
            }
        }
        .buttonStyle(.cardAction)
        .disabled(busy)
    }
}

/// An empty, error or offline screen: `ContentUnavailableView` with a Lucide icon.
struct EmptyState<Actions: View>: View {
    let title: String
    let icon: String
    var message: String? = nil
    @ViewBuilder var actions: Actions

    init(_ title: String, icon: String, message: String? = nil, @ViewBuilder actions: () -> Actions = { EmptyView() }) {
        self.title = title
        self.icon = icon
        self.message = message
        self.actions = actions()
    }

    var body: some View {
        ContentUnavailableView {
            Label {
                Text(title)
            } icon: {
                Icon(icon, size: 44, weight: 1.5, relativeTo: .largeTitle)
                    .foregroundStyle(Palette.tertiary)
            }
        } description: {
            if let message { Text(message) }
        } actions: {
            actions
        }
    }
}

/// "You're offline" with the number of changes waiting, for the top of a list.
struct OfflineNotice: View {
    let pending: Int
    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text("You're offline").font(.subheadline.weight(.semibold))
                Text(pending == 0 ? String(localized: "Changes you make will be sent when you're back online.")
                                  : String(localized: "\(pending) changes will be sent when you're back online."))
                    .font(.footnote)
                    .foregroundStyle(Palette.secondary)
            }
        } icon: {
            Icon("cloud-off", size: 20).foregroundStyle(Palette.warning)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Toast

/// The app's toast: a glass capsule at the top of the window with the message and, for an edit,
/// Undo. Errors stay until dismissed; others leave on their own (longer with VoiceOver).
struct ToastOverlay: View {
    @Bindable var state: AppState
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        // The capsule's glass materializes as it slides in (glass never fades); with Reduce Motion
        // it appears in place.
        GlassEffectContainer {
            ZStack {
                if let toast = state.toast {
                    ToastCapsule(toast: toast) { state.toast = nil }
                        .glassEffectTransition(.materialize)
                        .padding(.horizontal, 16)
                        .padding(.top, 4)
                        .transition(reduce ? .opacity : .move(edge: .top))
                        .id(toast.id)
                        .task(id: toast.id) {
                            AccessibilityNotification.Announcement(toast.undoTitle.map { "\(toast.text). \($0) available." } ?? toast.text).post()
                            guard !toast.isError else { return }
                            let seconds: Double = toast.undo == nil ? (voiceOver ? 5 : 2.6) : (voiceOver ? 12 : 4.5)
                            try? await Task.sleep(for: .seconds(seconds))
                            if state.toast?.id == toast.id { state.toast = nil }
                        }
                }
            }
        }
        .motion(Motion.standard, value: state.toast?.id)
    }
}

private struct ToastCapsule: View {
    let toast: ToastMessage
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Icon(toast.isError ? "circle-alert" : Lucide.resolve(toast.icon, fallback: "circle-check"), size: 20)
                .foregroundStyle(toast.isError ? Palette.danger : Palette.success)
            Text(toast.text)
                .font(.subheadline.weight(.medium))
                .foregroundStyle(Palette.ink)
                .lineLimit(3)
                .frame(maxWidth: .infinity, alignment: .leading)
            if let title = toast.undoTitle, let undo = toast.undo {
                Button(title) { undo(); dismiss() }
                    .font(.subheadline.weight(.semibold))
                    .buttonStyle(.borderless)
                    .frame(minHeight: 44)
            } else if toast.isError {
                Button { dismiss() } label: { Image(lucide: "x", size: 18) }
                    .buttonStyle(.borderless)
                    .frame(minWidth: 44, minHeight: 44)
                    .accessibilityLabel("Dismiss")
            }
        }
        .padding(.leading, 16)
        .padding(.trailing, toast.undo == nil && !toast.isError ? 16 : 6)
        .padding(.vertical, 6)
        .frame(minHeight: 48)
        .frame(maxWidth: 520)
        .glassEffect(.regular, in: Capsule())
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Prominent buttons

/// The system's prominent button with the label in `Palette.onAccent`: the tint is ink (near-black
/// in light mode, near-white in dark mode), so the system's white label would vanish in dark mode.
/// Works with any palette tint that inverts the same way (`Palette.danger`).
struct ProminentButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(.borderedProminent)
            .foregroundStyle(Palette.onAccent)
    }
}

/// The glass prominent button (floating controls), with the same label colour.
struct ProminentGlassButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        Button(configuration)
            .buttonStyle(.glassProminent)
            .foregroundStyle(Palette.onAccent)
    }
}

extension PrimitiveButtonStyle where Self == ProminentButtonStyle {
    /// Use instead of `.borderedProminent`.
    static var prominent: ProminentButtonStyle { ProminentButtonStyle() }
}

extension PrimitiveButtonStyle where Self == ProminentGlassButtonStyle {
    /// Use instead of `.glassProminent`.
    static var prominentGlass: ProminentGlassButtonStyle { ProminentGlassButtonStyle() }
}

// MARK: - Switches

/// The system switch on `Palette.toggle`, so its knob stays visible in dark mode. Put it on each
/// `Toggle` (`.toggleStyle(TaskeniSwitchStyle())`), never on a container: menu pickers draw their
/// options as toggles, and a container-wide toggle style disabled them.
struct TaskeniSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration)
            .toggleStyle(.switch)
            .tint(Palette.toggle)
    }
}
