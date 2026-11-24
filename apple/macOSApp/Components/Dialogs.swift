import SwiftUI

// The Mac app's modal design system: sheets for focused tasks, popovers for small contextual
// edits, and the type they share. HIG: sheets.md, modality.md, popovers.md, alerts.md; type scale:
// docs/TYPE_SCALE.md (macOS column).
//
// - A sheet is `DialogSheet`: a leading title (Title 3, 15 pt semibold) with an optional
//   subtitle (Callout 12, secondary), the content (usually a grouped `Form` on the sheet's own
//   material), and `DialogButtons` along the bottom: optional extra buttons leading, then Cancel
//   (Esc), then the default button rightmost (Return), disabled until the input is valid.
// - A popover is content with `.dialogPopover(width:)`: 14 pt padding, a fitted width, and an
//   optional `DialogPopoverTitle`.
// - Alerts and confirmation dialogs only confirm destructive actions that undo doesn't cover.

// MARK: - Type

extension Font {
    /// A sheet's or dialog's title: Title 3, 15 pt semibold.
    static let dialogTitle = Font.title3.weight(.semibold)
    /// A heading inside a sheet or popover: body, 13 pt semibold (never `.headline`, which is
    /// bold on the Mac).
    static let dialogHeading = Font.body.weight(.semibold)
    /// The line under a sheet's title: Callout, 12 pt.
    static let dialogSubtitle = Font.callout
    /// Helper text, captions and footers: Subheadline, 11 pt.
    static let dialogNote = Font.subheadline
}

// MARK: - Sizes

/// Standard Mac sheet widths.
enum DialogSize {
    /// One field or a short message (rename, new list, confirm with a choice).
    case small
    /// A form of a few rows.
    case form
    /// An editor, a list or a preview.
    case large
    case custom(CGFloat)

    var width: CGFloat {
        switch self {
        case .small: 440
        case .form: 520
        case .large: 680
        case .custom(let w): w
        }
    }
}

/// How a sheet's content takes its height.
enum DialogHeight {
    /// As tall as the content (short forms; the form doesn't scroll).
    case fitted
    /// Scrolls between a minimum and a maximum (long forms, lists).
    case scrolling(min: CGFloat = 280, ideal: CGFloat = 440, max: CGFloat = 720)
}

enum DialogMetrics {
    /// Outer padding of a sheet.
    static let margin: CGFloat = 20
    /// Inner corner radius (fields, rows, wells).
    static let innerRadius: CGFloat = 8
    /// Card corner radius inside a sheet.
    static let cardRadius: CGFloat = 12
    static let popoverPadding: CGFloat = 14
}

// MARK: - Sheet

/// A Mac sheet for one focused task. Put the fields in `content` as `Section`s when `form` is on
/// (the default): they're laid out in a grouped `Form` on the sheet's material.
struct DialogSheet<Content: View, Footer: View>: View {
    let title: String
    var subtitle: String?
    var size: DialogSize
    var height: DialogHeight
    var form: Bool
    @ViewBuilder var content: Content
    @ViewBuilder var footer: Footer

    init(_ title: String, subtitle: String? = nil, size: DialogSize = .form, height: DialogHeight = .fitted, form: Bool = true,
         @ViewBuilder content: () -> Content, @ViewBuilder footer: () -> Footer) {
        self.title = title
        self.subtitle = subtitle
        self.size = size
        self.height = height
        self.form = form
        self.content = content()
        self.footer = footer()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            DialogHeader(title: title, subtitle: subtitle)
                .padding(.horizontal, DialogMetrics.margin)
                .padding(.top, DialogMetrics.margin)
                .padding(.bottom, form ? 0 : 12)
            main
            footer
        }
        .frame(width: size.width)
        .modifier(DialogHeightModifier(height: height))
    }

    @ViewBuilder private var main: some View {
        if form {
            let f = Form { content }
                .formStyle(.grouped)
                .scrollContentBackground(.hidden)
            switch height {
            case .fitted: f.scrollDisabled(true).fixedSize(horizontal: false, vertical: true)
            case .scrolling: f
            }
        } else {
            content
                .padding(.horizontal, DialogMetrics.margin)
                .frame(maxWidth: .infinity, maxHeight: height.isFitted ? nil : .infinity, alignment: .topLeading)
        }
    }
}

extension DialogHeight {
    var isFitted: Bool { if case .fitted = self { true } else { false } }
}

private struct DialogHeightModifier: ViewModifier {
    let height: DialogHeight
    func body(content: Content) -> some View {
        switch height {
        case .fitted: content.fixedSize(horizontal: false, vertical: true)
        case .scrolling(let min, let ideal, let max): content.frame(minHeight: min, idealHeight: ideal, maxHeight: max)
        }
    }
}

/// A sheet's title and the optional line under it, leading-aligned.
struct DialogHeader: View {
    let title: String
    var subtitle: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(title)
                .font(.dialogTitle)
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle)
                    .font(.dialogSubtitle)
                    .foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - Buttons

/// The bottom bar of a sheet, in Mac order: `leading` (a destructive or secondary action, an
/// error, progress) on the left, then Cancel (Esc), then the default button (Return) on the right.
/// `cancel: nil` leaves only the default button (a "Done" after something was shown once).
struct DialogButtons<Leading: View>: View {
    let confirm: String
    var role: ButtonRole?
    var disabled = false
    var working = false
    var confirmIdentifier: String?
    var cancelTitle: String
    let cancel: (() -> Void)?
    let run: () -> Void
    @ViewBuilder var leading: Leading

    init(_ confirm: String, role: ButtonRole? = nil, disabled: Bool = false, working: Bool = false, identifier: String? = nil,
         cancelTitle: String = String(localized: "Cancel"), cancel: (() -> Void)?, run: @escaping () -> Void,
         @ViewBuilder leading: () -> Leading = { EmptyView() }) {
        self.confirm = confirm
        self.role = role
        self.disabled = disabled
        self.working = working
        self.confirmIdentifier = identifier
        self.cancelTitle = cancelTitle
        self.cancel = cancel
        self.run = run
        self.leading = leading()
    }

    var body: some View {
        HStack(spacing: 8) {
            leading
            Spacer(minLength: 12)
            if working { ProgressView().controlSize(.small).padding(.trailing, 4) }
            if let cancel {
                Button(cancelTitle, role: .cancel, action: cancel)
                    .keyboardShortcut(.cancelAction)
            }
            DialogDefaultButton(title: confirm, role: role, action: run)
                .disabled(disabled || working)
                .accessibilityIdentifier(confirmIdentifier ?? "dialog.confirm")
        }
        .controlSize(.regular)
        .padding(.horizontal, DialogMetrics.margin)
        .padding(.top, 12)
        .padding(.bottom, DialogMetrics.margin)
    }
}

/// The default (Return) button: the accent fill, or red for a destructive action.
struct DialogDefaultButton: View {
    let title: String
    var role: ButtonRole?
    let action: () -> Void

    var body: some View {
        if role == .destructive {
            Button(title, role: .destructive, action: action)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(DestructiveProminentStyle())
        } else {
            Button(title, action: action)
                .keyboardShortcut(.defaultAction)
                .buttonStyle(.prominent)
        }
    }
}

/// A filled red button (a destructive default action); the label is `onAccent`, which reads on
/// `danger` in both modes.
private struct DestructiveProminentStyle: PrimitiveButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        DestructiveBody(configuration: configuration)
    }

    private struct DestructiveBody: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled
        var body: some View {
            Button(configuration)
                .buttonStyle(.borderedProminent)
                .tint(Palette.danger)
                .foregroundStyle(isEnabled ? Palette.onAccent : Palette.tertiary)
        }
    }
}

// MARK: - Notes inside a sheet

/// A one-line problem shown in the button bar (a failed save), instead of an alert over the sheet.
struct DialogError: View {
    let message: String
    var body: some View {
        Label { Text(message) } icon: { Image(lucide: "circle-alert", size: 13) }
            .font(.dialogNote)
            .foregroundStyle(Palette.danger)
            .lineLimit(2)
            .accessibilityLabel(String(localized: "Error: \(message)"))
    }
}

// MARK: - Popovers

/// A popover's optional title (a 13 pt semibold heading).
struct DialogPopoverTitle: View {
    let title: String
    var subtitle: String?
    init(_ title: String, subtitle: String? = nil) {
        self.title = title
        self.subtitle = subtitle
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title)
                .font(.dialogHeading)
                .foregroundStyle(Palette.ink)
                .accessibilityAddTraits(.isHeader)
            if let subtitle {
                Text(subtitle).font(.dialogNote).foregroundStyle(Palette.secondary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    /// Standard popover content: 14 pt padding, a fitted width (240–320 pt is typical).
    func dialogPopover(width: CGFloat? = 280) -> some View {
        padding(DialogMetrics.popoverPadding)
            .frame(width: width)
    }
}
