import SwiftUI

/// The web app's building blocks (src/styles/skin.css, src/app-view/generated/*.jsx), so the
/// iPhone/iPad screens look like it: 8pt panels with a hairline, uppercase section titles, small
/// caps chips, ink buttons with 6pt corners, and the web's segmented control.
enum Web {
    // Corners (skin.css: controls 5–6px, cards and panels 8px).
    static let control: CGFloat = 6
    static let panel: CGFloat = 8

    /// Rows inside white cards: halfway between the page and the card (--tk-row).
    static let row = Color(platform: .dynamic(light: PlatformColor(hex: 0xF7F8F7), dark: PlatformColor(hex: 0x161A18)))
    /// Home's "At a glance" card (--tk-hero) and the ink on it.
    static let hero = Color(platform: .dynamic(light: PlatformColor(hex: 0xC3CBC5), dark: PlatformColor(hex: 0x2B3330)))
    static let heroSoftInk = Color(platform: .dynamic(light: PlatformColor(hex: 0x1E2120, alpha: 0.78), dark: PlatformColor(hex: 0xEEF2EF, alpha: 0.72)))
    /// White at 40% over the hero (the glance card's buttons and chips).
    static let heroWell = Color(platform: .dynamic(light: PlatformColor(white: 1, alpha: 0.4), dark: PlatformColor(hex: 0x1A1E1C, alpha: 0.4)))
    /// The light sidebar card (#D6DBD7 in light mode; the card colour in dark mode).
    static let sidebar = Color(platform: .dynamic(light: PlatformColor(hex: 0xD6DBD7), dark: PlatformColor(hex: 0x1A1E1C)))
    static let sidebarHover = Color(platform: .dynamic(light: PlatformColor(hex: 0x1E2120, alpha: 0.09), dark: PlatformColor(hex: 0x262B29)))
    static let sidebarInk2 = Color(platform: .dynamic(light: PlatformColor(hex: 0x2E3330), dark: PlatformColor(hex: 0xBFC6C1)))
    static let sidebarInk3 = Color(platform: .dynamic(light: PlatformColor(hex: 0x3D4440), dark: PlatformColor(hex: 0xA3ABA6)))
    /// --border-default and --border-subtle.
    static let border = Color(platform: .dynamic(light: PlatformColor(hex: 0x1E2120, alpha: 0.17), dark: PlatformColor(white: 0.94, alpha: 0.15)))
    static let borderSubtle = Theme.line
    /// The Ask Keni AI button's yellow (the Keni mark's own yellow), with dark ink.
    static let keniYellow = Color(platform: PlatformColor(hex: 0xF6E58D))

    /// Fixed inks on the pastel task fills (the same in both themes, like the web's #1B1A14).
    static let onPastel = Color(platform: PlatformColor(hex: 0x1B1A14))
    static let onPastel2 = Color(platform: PlatformColor(hex: 0x3A392D))
    static let pastelWell = Color(platform: PlatformColor(white: 1, alpha: 0.55))

    /// Due-date looks for tasks (controller.jsx PALETTE): fill and ink.
    static let coral = Color(hex: 0xE8A38B), coralInk = Color(hex: 0xC68577)
    static let yellow = Color(hex: 0xE6CFA6), yellowInk = Color(hex: 0x7A6400)
    static let blue = Color(hex: 0xA9D0D4), blueInk = Color(hex: 0x7AB5BA)
    static let muted = Color(hex: 0xE3E7E4), stone = Color(hex: 0x98A19B)
}

/// "AT A GLANCE", "YOUR TASKS": 12.5pt medium caps.
struct WebSectionTitle: View {
    let text: String
    var color: Color = Theme.ink
    var body: some View {
        Text(text)
            .font(.geist(size: 12.5, weight: .medium, relativeTo: .footnote))
            .textCase(.uppercase)
            .tracking(0.25)
            .foregroundStyle(color)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Small caps chips ("ASSIGNED TO YOU", "OVERDUE · 3 DAYS"): 10.5pt medium.
struct WebChip: View {
    let text: String
    var fill: Color? = nil
    var color: Color = Theme.ink
    var body: some View {
        Text(text)
            .font(.geist(size: 10.5, weight: .medium, relativeTo: .caption2))
            .textCase(.uppercase)
            .foregroundStyle(color)
            .padding(.horizontal, fill == nil ? 0 : 8)
            .padding(.vertical, fill == nil ? 0 : 5)
            .background(fill ?? .clear, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

extension View {
    /// A white panel with an 8pt corner and a hairline (the web's cards).
    func webPanel(padding: CGFloat? = nil, fill: Color = Theme.card) -> some View {
        self
            .padding(padding ?? 0)
            .background(fill, in: RoundedRectangle(cornerRadius: Web.panel, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: Web.panel, style: .continuous).strokeBorder(Web.borderSubtle))
    }
}

/// The web's buttons: ink (primary), outline (secondary) and subtle (no fill).
struct WebButtonStyle: ButtonStyle {
    enum Kind { case ink, outline, subtle, yellow }
    var kind: Kind = .ink
    var height: CGFloat = 36

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.geist(size: 14, weight: .medium, relativeTo: .subheadline))
            .lineLimit(1)
            .padding(.horizontal, kind == .subtle ? 8 : 14)
            .frame(minHeight: height)
            .foregroundStyle(foreground)
            .background(background(configuration.isPressed), in: RoundedRectangle(cornerRadius: Web.control, style: .continuous))
            .overlay {
                if kind == .outline { RoundedRectangle(cornerRadius: Web.control, style: .continuous).strokeBorder(Web.border) }
            }
            .contentShape(RoundedRectangle(cornerRadius: Web.control, style: .continuous))
            .opacity(configuration.isPressed ? 0.85 : 1)
    }

    private var foreground: Color {
        switch kind {
        case .ink: return Theme.onAction
        case .yellow: return Theme.inkFixed
        case .outline, .subtle: return Theme.ink
        }
    }

    private func background(_ pressed: Bool) -> Color {
        switch kind {
        case .ink: return Theme.action
        case .yellow: return Web.keniYellow
        case .outline: return pressed ? Theme.muted : Theme.card
        case .subtle: return pressed ? Theme.muted : .clear
        }
    }
}

/// The web's segmented control (DS.SegmentedControl, size sm): a sunken track with a white thumb.
struct WebSegmented<Value: Hashable>: View {
    let options: [(value: Value, label: String)]
    @Binding var selection: Value
    var height: CGFloat = 30

    var body: some View {
        HStack(spacing: 2) {
            ForEach(options.indices, id: \.self) { i in
                let o = options[i]
                let on = o.value == selection
                Button { withAnimation(.snappy(duration: 0.2)) { selection = o.value } } label: {
                    Text(o.label)
                        .font(.geist(size: 13, weight: on ? .medium : .regular, relativeTo: .footnote))
                        .foregroundStyle(on ? Theme.ink : Theme.ink2)
                        .lineLimit(1)
                        .padding(.horizontal, 10)
                        .frame(height: height - 4)
                        .background(on ? Theme.card : .clear, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                        .shadow(color: on ? .black.opacity(0.06) : .clear, radius: 1, y: 1)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
            }
        }
        .padding(2)
        .background(Theme.muted, in: RoundedRectangle(cornerRadius: Web.control, style: .continuous))
    }
}

/// A small tinted chip with an icon ("Workspace visible", "Private").
struct WebChipLabel: View {
    let icon: String
    let text: String
    let tone: Tone
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 10, weight: .medium))
            Text(text).font(.geist(size: 11.5, weight: .medium, relativeTo: .caption2))
        }
        .foregroundStyle(tone.fg)
        .padding(.horizontal, 7)
        .frame(height: 22)
        .background(tone.bg, in: RoundedRectangle(cornerRadius: 4, style: .continuous))
    }
}

extension View {
    /// A page in the iPad sidebar layout, titled as on the web: a light 30pt title at the top of the
    /// page instead of the navigation bar's title. `keepsBar` keeps the bar for the page's own
    /// buttons (Members › Invite); otherwise the bar goes, as the top bar has what's needed.
    func webPageTitle(_ title: String, keepsBar: Bool = false) -> some View {
        modifier(WebPageTitle(title: title, keepsBar: keepsBar))
    }
}

private struct WebPageTitle: ViewModifier {
    let title: String
    let keepsBar: Bool
    @Environment(Router.self) private var router

    func body(content: Content) -> some View {
        if router.usesSidebar {
            content
                .toolbarTitleDisplayMode(.inline)
                .toolbar(removing: .title)
                .toolbar(keepsBar ? .automatic : .hidden, for: .navigationBar)
                .safeAreaInset(edge: .top, spacing: 0) {
                    HStack {
                        Text(title)
                            .font(.geist(size: 30, weight: .light, relativeTo: .title))
                            .tracking(-1.1)
                            .foregroundStyle(Theme.ink)
                            .accessibilityAddTraits(.isHeader)
                        Spacer()
                    }
                    .padding(.horizontal, 32)
                    .padding(.top, keepsBar ? 4 : 20)
                    .padding(.bottom, 8)
                    .background(Theme.background)
                }
        } else {
            content
        }
    }
}
