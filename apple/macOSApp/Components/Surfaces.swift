import SwiftUI
import TaskeniKit

// Pages, cards, empty states, toasts and button styles for the Mac. System shapes, spacing and
// controls; Taskeni's colours. Same names as the iPhone/iPad components, so screens read alike.

enum Metrics {
    /// Cards on a page (Home's cards, settings groups): a Mac grouped form's section radius.
    static let cardRadius: CGFloat = 12
    /// A page's side margin around cards.
    static let pageMargin: CGFloat = 20
    /// The smallest comfortable pointer target (Mac controls are smaller than touch targets).
    static let touch: CGFloat = 24
    /// The task panel's widths.
    static let inspectorMin: CGFloat = 320
    static let inspectorIdeal: CGFloat = 380
    static let inspectorMax: CGFloat = 560
}

extension View {
    /// A page on Taskeni's grouped background (Home, workspace pages).
    func groupedPage() -> some View {
        scrollContentBackground(.hidden)
            .background(Palette.background)
    }

    /// A card: content on the surface colour in a continuous rounded rectangle with a hairline,
    /// inner shapes concentric to it.
    func card(padding: CGFloat = 16) -> some View {
        self.padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(Palette.surface, in: RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous)
                    .strokeBorder(Palette.separator, lineWidth: 0.5)
            }
            .containerShape(RoundedRectangle(cornerRadius: Metrics.cardRadius, style: .continuous))
    }
}

/// A card's heading: title (and an optional trailing control).
struct CardHeader<Trailing: View>: View {
    let title: String
    var icon: String? = nil
    @ViewBuilder var trailing: Trailing

    init(_ title: String, icon: String? = nil, @ViewBuilder trailing: () -> Trailing = { EmptyView() }) {
        self.title = title
        self.icon = icon
        self.trailing = trailing()
    }

    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Label {
                Text(title).font(.body.weight(.semibold)).foregroundStyle(Palette.ink)
            } icon: {
                if let icon { Icon(icon, size: 14, relativeTo: .headline).foregroundStyle(Palette.secondary) }
            }
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
        }
    }
}

/// An empty, error or offline page: `ContentUnavailableView` with a Lucide icon.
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
                Icon(icon, size: 36, weight: 1.5, relativeTo: .largeTitle)
                    .foregroundStyle(Palette.tertiary)
            }
        } description: {
            if let message { Text(message) }
        } actions: {
            actions
        }
    }
}

/// "You're offline" with the number of changes waiting.
struct OfflineNotice: View {
    let pending: Int
    var body: some View {
        Label {
            VStack(alignment: .leading, spacing: 2) {
                Text("You're offline").font(.subheadline.weight(.medium))
                Text(pending == 0 ? String(localized: "Changes you make will be sent when you're back online.")
                                  : String(localized: "\(pending) changes will be sent when you're back online."))
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
            }
        } icon: {
            Icon("cloud-off", size: 16).foregroundStyle(Palette.warning)
        }
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Toast

/// The window's toast: a glass capsule at the top of the page, just under the toolbar (it never
/// covers the toolbar's glass), with the message and, for an edit, Undo. Errors stay until
/// dismissed; others leave on their own.
struct ToastOverlay: View {
    @Bindable var state: AppState
    @Environment(\.accessibilityVoiceOverEnabled) private var voiceOver
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        GlassEffectContainer {
            ZStack {
                if let toast = state.toast {
                    ToastCapsule(toast: toast, undo: { runUndo(toast) }) { state.toast = nil }
                        .glassEffectTransition(.materialize)
                        .padding(.horizontal, 16)
                        .padding(.top, 8)
                        // Glass never fades: `.materialize` brings it in and out; it also drops in from
                        // the toolbar unless Reduce Motion.
                        .transition(reduce ? .identity : .move(edge: .top))
                        .id(toast.id)
                        .task(id: toast.id) {
                            AccessibilityNotification.Announcement(toast.undoTitle.map { "\(toast.text). \($0) available." } ?? toast.text).post()
                            register(toast)
                            guard !toast.isError else { return }
                            let seconds: Double = toast.undo == nil ? (voiceOver ? 5 : 3) : (voiceOver ? 12 : 6)
                            try? await Task.sleep(for: .seconds(seconds))
                            if state.toast?.id == toast.id { state.toast = nil }
                        }
                }
            }
        }
        .motion(Motion.standard, value: state.toast?.id)
    }

    /// An edit's Undo also goes on the window's undo stack (`ToastMessage.undoName`), so ⌘Z
    /// ("Undo Archive") reaches it during the toast and after.
    private func register(_ toast: ToastMessage) {
        guard let name = toast.undoName, let undo = toast.undo, ToastUndoTokens.byToast[toast.id] == nil else { return }
        let state = state
        let id = toast.id
        // A toast knows only how to reverse its edit, so there's no Redo after undoing it.
        ToastUndoTokens.byToast[id] = MacUndo.register(name, undo: {
            undo()
            if state.toast?.id == id { state.toast = nil }
        }, redo: nil)
        ToastUndoTokens.trim()
    }

    /// The toast's Undo button: undoes, and takes the edit off the undo stack so ⌘Z can't undo
    /// it a second time.
    private func runUndo(_ toast: ToastMessage) {
        if let token = ToastUndoTokens.byToast.removeValue(forKey: toast.id) {
            MacUndo.undo(token)
        } else {
            toast.undo?()
        }
    }
}

/// The undo entries recent toasts put on the stack (see `ToastOverlay.register`).
@MainActor
private enum ToastUndoTokens {
    static var byToast: [UUID: MacUndo.Token] = [:]
    static func trim() { if byToast.count > 40 { byToast.removeAll() } }
}

private struct ToastCapsule: View {
    let toast: ToastMessage
    let undo: () -> Void
    let dismiss: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Icon(toast.isError ? "circle-alert" : Lucide.resolve(toast.icon, fallback: "circle-check"), size: 16)
                .foregroundStyle(toast.isError ? Palette.danger : Palette.success)
            Text(toast.text)
                .font(.callout.weight(.medium))
                .foregroundStyle(Palette.ink)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            if let title = toast.undoTitle, toast.undo != nil {
                Button(title) { self.undo(); dismiss() }
                    .buttonStyle(.borderless)
                    .fontWeight(.semibold)
            }
            if toast.isError || toast.undo != nil {
                Button { dismiss() } label: { Image(lucide: "x", size: 13) }
                    .buttonStyle(.icon)
                    .foregroundStyle(Palette.secondary)
                    .accessibilityLabel("Dismiss")
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .frame(maxWidth: 520)
        .glassEffect(.regular, in: Capsule())
        .accessibilityElement(children: .contain)
    }
}

// MARK: - Buttons

/// The system's prominent button with the label in `Palette.onAccent`: the tint is ink (near-black
/// in light mode, near-white in dark mode), so the system's white label would vanish in dark mode.
/// Disabled, it keeps the system's dimmed label (an `onAccent` label vanished on the grey fill).
struct ProminentButtonStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        ProminentBody(configuration: configuration)
    }

    private struct ProminentBody: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        var body: some View {
            if isEnabled {
                Button(configuration).buttonStyle(.borderedProminent).foregroundStyle(Palette.onAccent)
            } else {
                Button(configuration).buttonStyle(.borderedProminent)
            }
        }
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

/// The system switch on `Palette.toggle`, so its knob stays visible in dark mode. Put it on each
/// `Toggle`, never on a container.
struct TaskeniSwitchStyle: ToggleStyle {
    func makeBody(configuration: Configuration) -> some View {
        Toggle(configuration)
            .toggleStyle(.switch)
            .tint(Palette.toggle)
    }
}

// MARK: - Hover

/// A row's hover and selection fill for custom (non-`List`) rows: the system's selection colour
/// when selected, a faint ink wash on hover. Pointer-only; no motion.
struct RowHighlight: ViewModifier {
    var selected = false
    var radius: CGFloat = 6
    @State private var hovering = false
    /// Increase Contrast strengthens the washes, as it does every text colour.
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        let strong = contrast == .increased
        content
            .background {
                RoundedRectangle(cornerRadius: radius, style: .continuous)
                    .fill(selected ? Color.accentColor.opacity(strong ? 0.30 : 0.18)
                          : (hovering ? Palette.ink.opacity(strong ? 0.16 : 0.07) : .clear))
            }
            .onHover { hovering = $0 }
    }
}

/// A card header's link ("See All", "Open Inbox"): secondary text with a trailing chevron that
/// turns ink under the pointer, with the link pointer, so it reads as something to click rather
/// than as part of the card's title.
struct CardLinkButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        CardLinkLabel(configuration: configuration)
    }

    private struct CardLinkLabel: View {
        let configuration: ButtonStyleConfiguration
        @State private var hovering = false
        var body: some View {
            HStack(spacing: 3) {
                configuration.label
                Image(lucide: "chevron-right", size: 11, weight: 2.2)
            }
            .font(.subheadline.weight(.medium))
            .foregroundStyle(hovering || configuration.isPressed ? Palette.ink : Palette.secondary)
            .contentShape(Rectangle())
            .onHover { hovering = $0 }
            .pointerStyle(.link)
        }
    }
}

extension ButtonStyle where Self == CardLinkButtonStyle {
    /// See `CardLinkButtonStyle`.
    static var cardLink: CardLinkButtonStyle { CardLinkButtonStyle() }
}

extension View {
    func rowHighlight(selected: Bool = false, radius: CGFloat = 6) -> some View {
        modifier(RowHighlight(selected: selected, radius: radius))
    }
}
