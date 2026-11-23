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

/// A card's heading: title (and an optional trailing control), in the system's headline style.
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
                Text(title).font(.headline).foregroundStyle(Palette.ink)
            } icon: {
                if let icon { Icon(icon, size: 18, relativeTo: .headline).foregroundStyle(Palette.secondary) }
            }
            .accessibilityAddTraits(.isHeader)
            Spacer(minLength: 8)
            trailing
        }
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
