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

    /// A grouped list or form in a sheet with a partial (`.medium`) detent: no page fill, so the
    /// sheet shows the system's Liquid Glass at the partial height and turns opaque by itself at
    /// full height. Rows keep `cellBackground()`. Never add `presentationBackground` to these sheets:
    /// it replaces the glass and stops the sheet morphing out of its source (owner, 2026-11-24).
    func groupedSheet() -> some View {
        scrollContentBackground(.hidden)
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
                Text("You're offline").font(.subheadline.weight(.medium))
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

// MARK: - Settings rows

/// The tinted rounded tile the system's Settings puts beside each row, with a Lucide glyph. Every
/// settings-type row has one: Settings, the Workspace pages and Board Settings (owner,
/// 2026-11-24). Content rows (a task's details) stay plain.
struct SettingsTile: View {
    let icon: String
    var tone: String = "gray"
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 30

    var body: some View {
        let s = min(side, 48)
        Image(lucide: icon, size: s * 0.62, weight: 2)
            .foregroundStyle(Palette.inkFixed)
            .frame(width: s, height: s)
            .background(Tone.of(tone).solid, in: RoundedRectangle(cornerRadius: s * 0.26, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A Settings row's title beside its tile.
struct SettingsRowLabel: View {
    let title: String
    let icon: String
    var tone: String = "gray"

    init(_ title: String, icon: String, tone: String = "gray") {
        self.title = title
        self.icon = icon
        self.tone = tone
    }

    var body: some View {
        Label {
            Text(title).foregroundStyle(Palette.ink)
        } icon: {
            SettingsTile(icon: icon, tone: tone)
        }
    }
}

// MARK: - Toast

/// The app's toast: a glass capsule just under the top bar of the page that's showing, with the
/// message and, for an edit, Undo. Errors stay until dismissed; others leave on their own (longer
/// with VoiceOver, and an Undo toast stays 8 seconds), and the wait pauses while a finger rests
/// on the toast.
///
/// An edit's Undo also goes on the window's undo stack (`ToastMessage.undoName`), so shaking the
/// iPhone or ⌘Z on an iPad keyboard undoes it too, during the toast and after.
///
/// Each window has one `toastDriver()` (the timer, the VoiceOver announcement and the undo
/// registration) and every page that can show the toast is a `toastHost()`: a tab's first page,
/// each pushed page, and sheets that show toasts (Settings, Quick add, Keni AI on iPhone). Only
/// the host that appeared last shows the capsule, so it's always the page in front, under its
/// navigation bar rather than over the bar's glass buttons (owner, 2026-11-24). With no host on
/// screen the window shows it at its own top.
@MainActor
@Observable
final class ToastCenter {
    /// Hosts on screen, in the order they appeared; the last one shows the toast.
    private(set) var hosts: [UUID] = []
    /// A finger rests on the toast (its countdown pauses).
    var touching = false
    /// The window's undo manager, set by the driver.
    @ObservationIgnored weak var undoManager: UndoManager?
    /// The objects recent toasts' undos are registered under (the undo manager holds them weakly),
    /// so a toast's own Undo button can take its entry off the stack.
    @ObservationIgnored private var undoTargets: [(id: UUID, target: ToastUndoTarget)] = []

    var active: UUID? { hosts.last }

    func appear(_ id: UUID) {
        hosts.removeAll { $0 == id }
        hosts.append(id)
    }

    func disappear(_ id: UUID) {
        hosts.removeAll { $0 == id }
    }

    /// Puts an edit's undo on the window's undo stack, named for the edit ("Undo Archive").
    func register(_ toast: ToastMessage, state: AppState) {
        guard let name = toast.undoName, let undo = toast.undo, let undoManager,
              !undoTargets.contains(where: { $0.id == toast.id }) else { return }
        let target = ToastUndoTarget()
        undoTargets.append((toast.id, target))
        if undoTargets.count > 20 { undoTargets.removeFirst(undoTargets.count - 20) }
        undoManager.registerUndo(withTarget: target) { _ in
            undo()
            if state.toast?.id == toast.id { state.toast = nil }
        }
        undoManager.setActionName(name)
    }

    /// The toast's Undo button: undoes, and takes the edit off the undo stack so a shake can't
    /// undo it a second time.
    func runUndo(_ toast: ToastMessage) {
        if let i = undoTargets.firstIndex(where: { $0.id == toast.id }) {
            undoManager?.removeAllActions(withTarget: undoTargets[i].target)
            undoTargets.remove(at: i)
        }
        toast.undo?()
    }
}

extension EnvironmentValues {
    /// The window's toast center (set by `toastDriver()`).
    @Entry var toastCenter: ToastCenter? = nil
}

extension View {
    /// Once per window, at its root: runs the toasts (see `ToastCenter`).
    func toastDriver(_ state: AppState) -> some View {
        modifier(ToastDriver(state: state))
    }

    /// A page or sheet that shows the toast under its navigation bar while it's in front. Put it
    /// on the content inside a `NavigationStack` (the root page and each pushed page), not on the
    /// stack, so the capsule lands below the bar. `enabled: false` keeps a view from showing it
    /// (Keni AI in the iPad inspector, where the page beside it shows it).
    func toastHost(_ enabled: Bool = true) -> some View {
        modifier(ToastHost(enabled: enabled))
    }
}

private struct ToastDriver: ViewModifier {
    @Bindable var state: AppState
    @State private var center = ToastCenter()
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.undoManager) private var undoManager

    func body(content: Content) -> some View {
        content
            .environment(\.toastCenter, center)
            // No host on screen (a moment between pages): the window's top, as a fallback.
            .overlay(alignment: .top) {
                if center.hosts.isEmpty { ToastPresenter(state: state, center: center) }
            }
            .onAppear { center.undoManager = undoManager }
            .onChange(of: undoManager) { _, manager in center.undoManager = manager }
            .task(id: state.toast?.id) { await run() }
    }

    /// Announces the toast, registers its undo, and takes it away when its time is up.
    private func run() async {
        guard let toast = state.toast else { return }
        center.undoManager = center.undoManager ?? undoManager
        AccessibilityNotification.Announcement(toast.undoTitle.map { "\(toast.text). \($0) available." } ?? toast.text).post()
        center.register(toast, state: state)
        guard !toast.isError else { return }
        var remaining: Double = toast.undo == nil ? (voiceOver ? 5 : 2.6) : (voiceOver ? 12 : 8)
        // Counts down only while nothing is touching the toast; a lifted finger leaves at least
        // two seconds to read it.
        while remaining > 0 {
            try? await Task.sleep(for: .milliseconds(250))
            if Task.isCancelled { return }
            if center.touching { remaining = max(remaining, 2) } else { remaining -= 0.25 }
        }
        if state.toast?.id == toast.id { state.toast = nil }
    }
}

private struct ToastHost: ViewModifier {
    let enabled: Bool
    @Environment(\.toastCenter) private var center
    @State private var id = UUID()

    func body(content: Content) -> some View {
        content
            .overlay(alignment: .top) {
                if enabled, let center, center.active == id {
                    ToastPresenter(state: .shared, center: center)
                }
            }
            .onAppear { if enabled { center?.appear(id) } }
            .onDisappear { center?.disappear(id) }
    }
}

/// The capsule in a host. Its glass materializes as it slides in from the bar (glass never
/// fades); with Reduce Motion it materializes in place, without the slide.
private struct ToastPresenter: View {
    @Bindable var state: AppState
    @Bindable var center: ToastCenter
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        GlassEffectContainer {
            ZStack {
                if let toast = state.toast {
                    ToastCapsule(toast: toast, touching: $center.touching, undo: { center.runUndo(toast) }) { state.toast = nil }
                        .glassEffectTransition(.materialize)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        .transition(reduce ? .identity : .move(edge: .top))
                        .id(toast.id)
                }
            }
        }
        .motion(Motion.standard, value: state.toast?.id)
    }
}

/// What a toast's undo is registered under (see `ToastCenter.register`).
private final class ToastUndoTarget {}

private struct ToastCapsule: View {
    let toast: ToastMessage
    @Binding var touching: Bool
    let undo: () -> Void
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
            if let title = toast.undoTitle, toast.undo != nil {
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
        // A finger resting on the toast holds it (alongside the Undo button's own tap).
        .simultaneousGesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in if !touching { touching = true } }
                .onEnded { _ in touching = false }
        )
        .onDisappear { touching = false }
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

// MARK: - Modals

extension View {
    /// A confirmation dialog anchored to this view (the row or button that asked for it), shown
    /// while `pending` holds `item`. iPad and iOS 26 draw the dialog from its source, so it belongs
    /// on the row, not on the page (HIG: action sheets). SwiftUI adds Cancel.
    func confirmation<Item: Identifiable, Actions: View, Message: View>(
        _ title: String, for item: Item, pending: Binding<Item?>,
        @ViewBuilder actions: @escaping (Item) -> Actions,
        @ViewBuilder message: @escaping (Item) -> Message
    ) -> some View {
        confirmationDialog(title, isPresented: Binding(get: { pending.wrappedValue?.id == item.id },
                                                       set: { if !$0, pending.wrappedValue?.id == item.id { pending.wrappedValue = nil } }),
                           titleVisibility: .visible, presenting: item, actions: actions, message: message)
    }

    /// A sheet with unsaved edits: swiping it down doesn't close it but asks, as Cancel does,
    /// whether to discard them (HIG: sheets). Pair with `DiscardCancelButton` on the same `asking`.
    func confirmsDiscard(_ dirty: Bool, asking: Binding<Bool>) -> some View {
        interactiveDismissDisabled(dirty)
            .background {
                SheetDismissAttempt { if dirty { asking.wrappedValue = true } }
                    .frame(width: 0, height: 0)
                    .accessibilityHidden(true)
            }
    }
}

/// Cancel for a sheet with edits: closes at once when nothing changed, otherwise asks (from the
/// button) whether to discard the changes.
struct DiscardCancelButton: View {
    let dirty: Bool
    @Binding var asking: Bool
    var discard: (() -> Void)? = nil
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        Button(role: .cancel) { if dirty { asking = true } else { close() } }
            .confirmationDialog(String(localized: "Discard your changes?"), isPresented: $asking, titleVisibility: .visible) {
                Button("Discard Changes", role: .destructive) { close() }
                Button("Keep Editing", role: .cancel) {}
            }
    }

    private func close() {
        if let discard { discard() } else { dismiss() }
    }
}

/// Tells the sheet it sits in when someone swipes it down while `interactiveDismissDisabled` holds
/// it (UIKit's `presentationControllerDidAttemptToDismiss`, which SwiftUI doesn't expose). It sits
/// in front of SwiftUI's own delegate and forwards everything else to it.
private struct SheetDismissAttempt: UIViewControllerRepresentable {
    let attempt: () -> Void

    func makeUIViewController(context: Context) -> Controller { Controller() }

    func updateUIViewController(_ controller: Controller, context: Context) {
        controller.proxy.attempt = attempt
        controller.install()
    }

    final class Controller: UIViewController {
        let proxy = DismissAttemptProxy()

        override func viewDidAppear(_ animated: Bool) {
            super.viewDidAppear(animated)
            install()
        }

        override func viewWillDisappear(_ animated: Bool) {
            super.viewWillDisappear(animated)
            // Hand the sheet back to SwiftUI's delegate.
            if let pc = presentationController, pc.delegate === proxy { pc.delegate = proxy.original }
        }

        func install() {
            guard let pc = presentationController, pc.delegate !== proxy else { return }
            proxy.original = pc.delegate
            pc.delegate = proxy
        }
    }
}

private final class DismissAttemptProxy: NSObject, UIAdaptivePresentationControllerDelegate {
    nonisolated(unsafe) weak var original: (any UIAdaptivePresentationControllerDelegate)?
    nonisolated(unsafe) var attempt: () -> Void = {}

    nonisolated override func responds(to aSelector: Selector!) -> Bool {
        super.responds(to: aSelector) || ((original as AnyObject?)?.responds(to: aSelector) ?? false)
    }

    nonisolated override func forwardingTarget(for aSelector: Selector!) -> Any? {
        if let original, (original as AnyObject).responds(to: aSelector) { return original }
        return super.forwardingTarget(for: aSelector)
    }

    func presentationControllerDidAttemptToDismiss(_ presentationController: UIPresentationController) {
        original?.presentationControllerDidAttemptToDismiss?(presentationController)
        attempt()
    }
}
