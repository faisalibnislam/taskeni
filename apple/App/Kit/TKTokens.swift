import SwiftUI

/// The web app's design tokens (src/styles/tokens/*.css as overridden by src/styles/skin.css), light
/// and Dark Sage. Every custom component in App/Kit draws from these; nothing here is an iOS default.
enum TK {
    private static func c(_ light: UInt32, _ dark: UInt32) -> Color {
        Color(platform: .dynamic(light: PlatformColor(hex: light), dark: PlatformColor(hex: dark)))
    }
    private static func ca(_ light: UInt32, _ la: CGFloat, _ dark: UInt32, _ da: CGFloat) -> Color {
        Color(platform: .dynamic(light: PlatformColor(hex: light, alpha: la), dark: PlatformColor(hex: dark, alpha: da)))
    }
    /// With Increase Contrast values (hex, or hex and alpha).
    private static func c(_ light: UInt32, _ dark: UInt32, hc lightHC: UInt32, _ darkHC: UInt32) -> Color {
        Color(platform: .dynamic(light: PlatformColor(hex: light), dark: PlatformColor(hex: dark),
                                 lightHC: PlatformColor(hex: lightHC), darkHC: PlatformColor(hex: darkHC)))
    }
    private static func ca(_ light: UInt32, _ la: CGFloat, _ dark: UInt32, _ da: CGFloat, hc lha: CGFloat, _ dha: CGFloat) -> Color {
        Color(platform: .dynamic(light: PlatformColor(hex: light, alpha: la), dark: PlatformColor(hex: dark, alpha: da),
                                 lightHC: PlatformColor(hex: light, alpha: lha), darkHC: PlatformColor(hex: dark, alpha: dha)))
    }

    // MARK: surfaces
    static let page = c(0xEEF0EE, 0x121514)
    static let surface = c(0xFFFFFF, 0x1A1E1C)            // --surface-default: cards, menus, sheets
    static let subtle = c(0xF6F7F6, 0x161A18)
    static let muted = c(0xE3E7E4, 0x222725)
    static let sunken = c(0xE3E7E4, 0x0E100F)
    static let hover = c(0xE3E7E4, 0x262B29)              // pressed rows (the web's hover)
    static let active = c(0xD8DDD9, 0x2F3532)
    static let inverse = c(0x1E2120, 0xEEF2EF)
    static let accent = c(0x1E2120, 0xEEF2EF)             // primary button fill (ink)
    static let accentPressed = c(0x353A37, 0xDAE0DC)
    static let accentSubtle = c(0xF7E6DE, 0x2E1F19)
    static let dangerSubtle = c(0xFBEDE8, 0x2E1D17)
    static let dangerSubtlePressed = c(0xF5D6CC, 0x40271F) // --red-100
    static let successSubtle = c(0xEEF4E6, 0x1D2519)
    static let infoSubtle = c(0xEAF3F4, 0x162527)
    static let warningSubtle = c(0xF8F1DF, 0x2A2414)
    static let row = c(0xF7F8F7, 0x161A18)                // --tk-row: rows inside white cards
    static let hero = c(0xC3CBC5, 0x2B3330)
    /// A light dim behind sheets and dialogs, no blur (the web's --surface-scrim).
    static let scrim = ca(0x1D2520, 0.22, 0x040605, 0.4)
    static let translucent = ca(0xFAFCF8, 0.82, 0x1A1E1C, 0.84)
    static let sidebar = c(0xD6DBD7, 0x1A1E1C)

    // MARK: text
    static let ink = c(0x1E2120, 0xEEF2EF)
    static let ink2 = c(0x4F5652, 0xBFC6C1)
    static let ink3 = c(0x5B635E, 0xA3ABA6, hc: 0x444A46, 0xC4CBC6)
    static let placeholder = c(0x6F7772, 0x8E9691, hc: 0x4F5652, 0xB4BBB6)
    static let disabled = c(0xA3ABA6, 0x5E6662)
    static let onAccent = c(0xFFFFFF, 0x121514)           // --text-inverse
    static let danger = c(0xA23F28, 0xF2AE97)
    static let success = c(0x4F6A2E, 0xB5D38C)
    static let warning = c(0x7A5A12, 0xE3C987)
    static let info = c(0x36707A, 0x9FD0D5)
    /// Unread counts (white text on it is 6.4:1): #A23F28 in both themes.
    static let unread = Color(platform: PlatformColor(hex: 0xA23F28))
    /// The unread dot, with no text on it: lighter in dark mode so it shows on dark surfaces
    /// (#A23F28 was 2.6:1 on #1A1E1C; #F2AE97 is 9:1).
    static let unreadDot = c(0xA23F28, 0xF2AE97)
    /// Swipe-action fills under the system's white labels: dark enough in both themes (5:1 and up).
    static let swipeDone = Color(platform: PlatformColor(hex: 0x4F6A2E))
    static let swipeLater = Color(platform: PlatformColor(hex: 0x7A5A12))
    static let swipeInfo = Color(platform: PlatformColor(hex: 0x36707A))
    /// The pale amber wash on what an opened task was opened for (the web's --amber-50 tk-target).
    static let flash = c(0xF8F1DF, 0x3A3018)
    static let highlight = c(0xCF7656, 0xE3A58C)          // terracotta: never carries text in light mode
    static let sage500 = c(0x7D857F, 0x7F8782)

    // MARK: borders
    // Increase Contrast makes hairlines and field outlines clearly visible.
    static let borderSubtle = ca(0x1E2120, 0.08, 0xEEF2EF, 0.08, hc: 0.30, 0.30)
    static let border = ca(0x1E2120, 0.17, 0xEEF2EF, 0.15, hc: 0.45, 0.45)
    static let borderStrong = ca(0x1E2120, 0.28, 0xEEF2EF, 0.26, hc: 0.60, 0.60)
    static let focus = c(0x1E2120, 0xE3A58C)
    static let focusRing = ca(0xCF7656, 0.45, 0xE3A58C, 0.45)

    // MARK: states and data
    static let stateSuccess = c(0xB4D18E, 0xA3C27E)
    static let stateInfo = c(0xA9D0D4, 0x97C3C7)
    static let stateWarning = c(0xE2C680, 0xD9BE78)
    static let stateDanger = c(0xE8A38B, 0xE09A80)
    static let stateNeutral = c(0xB4BCB6, 0x5E6662)
    static let dangerFill = c(0xCF7656, 0xE09A80)          // --state-danger as a button fill (destructive)
    static let data = [c(0xE3A58C, 0xDDA088), c(0xA9D0D4, 0x97C3C7), c(0xB4D18E, 0xA3C27E), c(0xE2C680, 0xD9BE78), c(0xE6B8C4, 0xD9A9B6), c(0xC9C3E3, 0xB4AED6)]
    static let keniYellow = Color(platform: PlatformColor(hex: 0xF8E77F))
    static let keniYellowPressed = Color(platform: PlatformColor(hex: 0xF2DC5A))
    static let inkFixed = Color(platform: PlatformColor(hex: 0x1E2120))

    static func priority(_ p: String) -> (dot: Color, ink: Color) {
        switch p {
        case "urgent": return (c(0xB4553B, 0xE5876C), c(0x96391F, 0xF4AA95))
        case "high": return (c(0xC8692A, 0xEC9C5F), c(0x8A4512, 0xF2B585))
        case "medium": return (c(0x4A8C93, 0x7FBDC3), c(0x2D676D, 0x9FD0D5))
        case "low": return (c(0x6A8642, 0xA3C27A), c(0x4A622C, 0xB9D68B))
        default: return (c(0x7D857F, 0x7F8782), c(0x4F5652, 0xBFC6C1))
        }
    }

    // MARK: radii: the web's, on every device (skin.css overrides tokens/radii.css)
    /// The web renders xs 2, sm 3, md 4, lg 5, xl 6, 2xl 7, 3xl/4xl/pill 8. Each component takes the
    /// web component's radius, on iPhone and iPad alike: corners match the web, whatever the size.
    enum R {
        static let xs: CGFloat = 2, sm: CGFloat = 3, md: CGFloat = 4, lg: CGFloat = 5, xl: CGFloat = 6
        static let xxl: CGFloat = 7, card: CGFloat = 8

        /// Buttons and icon buttons (ds/buttons: sm 4, md 5, lg 6).
        static func button(_ size: TKSize) -> CGFloat { size == .sm ? md : size == .lg ? xl : lg }
        /// A field by its height (Input md 36pt: 5; lg 44pt and up: 6).
        static func field(height: CGFloat) -> CGFloat { height >= 40 ? xl : lg }
        /// Segmented control, concentric (thumb + its 2pt padding): track 6 with a 4pt thumb, 5 and 3
        /// when small. The web's SegmentedControl uses the same pairs.
        static func segmentTrack(_ size: TKSize) -> CGFloat { size == .sm ? lg : xl }
        static func segmentThumb(_ size: TKSize) -> CGFloat { size == .sm ? sm : md }
        /// Checkbox (2 small, 3 regular), menu item 4, tooltip 4, popover and toast 6.
        static let checkbox = sm, menuItem = md, tooltip = md, popover = xl
        /// Lists and tables (DataTable, board List, My tasks, Search results): 7. Cards, panels,
        /// dialogs, sheets and settings sections: 8.
        static let list = xxl, dialog = card
        /// Workspace tiles and square avatars: the web's wsTile, min(5, size / 4).
        static func tile(_ size: CGFloat) -> CGFloat { min(lg, (size / 4).rounded()) }
    }

    /// The iPhone touch sizes (iPad and the Mac keep the web's sizes; corners are the web's on both):
    /// - Primary (ink), Secondary (white, hairline), Keni (yellow), Destructive: 44pt tall.
    /// - Quiet (subtle): no box until pressed; icon-only ones draw 36pt inside a 44pt touch area.
    /// - Icon buttons follow the same tiers: bordered ones are 44×44, quiet ones 36×36.
    /// - Chips and filter pills: 44pt capsules (the web's filter chips are capsules too).
    enum Phone {
        static let control: CGFloat = 44
        static let quietIcon: CGFloat = 36
    }

    // MARK: spacing
    static let pagePad: CGFloat = 16          // --pad-page-x-mobile
    static let cardPad: CGFloat = 16

    // MARK: type (Phase 4: San Francisco for UI, Geist for content; all scale with Dynamic Type)
    // The Geist styles are computed, not stored: each reads Bold Text (`TypeSettings`), so a view
    // that uses one redraws a face heavier when the setting changes. The SF styles get it from the system.
    /// The app's one type scale, at Apple's text-style sizes on iPhone and iPad alike (34, 28, 22,
    /// 17, 15, 13, 12). UI text (rows, labels, buttons, metadata) is San Francisco through the system
    /// text styles, so it gets SF's optical sizes and tracking. Content keeps Geist: big headings,
    /// numbers and task titles. Sentence case everywhere.
    enum Font {
        /// Geist at a given size, for the kit's own building blocks only; screens use the named styles below.
        static func of(_ size: CGFloat, _ weight: SwiftUI.Font.Weight = .regular, _ style: SwiftUI.Font.TextStyle = .body) -> SwiftUI.Font {
            .geist(size: size, weight: weight, relativeTo: style)
        }

        // Content: Geist.
        /// Big numbers (the gauge, metrics). Large Title.
        static var display: SwiftUI.Font { of(34, .light, .largeTitle) }
        /// Big figures and page heroes. Title 1.
        static var displaySm: SwiftUI.Font { of(28, .light, .title) }
        /// Page and task titles drawn in the page. Title 1.
        static var title: SwiftUI.Font { of(28, .light, .title) }
        /// Stat figures in cards (counts, scores). Title 2.
        static var number: SwiftUI.Font { of(22, .medium, .title2) }
        /// Section heroes, names at the top of a page. Title 2.
        static var heading: SwiftUI.Font { of(22, .regular, .title2) }
        /// A task's title in a list row. Body.
        static var taskTitle: SwiftUI.Font { of(17, .regular, .body) }
        static var taskTitleMedium: SwiftUI.Font { of(17, .medium, .body) }
        /// A task's title on a card (board cards, Home's cards, subtasks). Subheadline.
        static var taskTitleSm: SwiftUI.Font { of(15, .regular, .subheadline) }
        static var taskTitleSmMedium: SwiftUI.Font { of(15, .medium, .subheadline) }

        // UI: San Francisco text styles.
        /// Card titles and row titles that lead. Headline.
        static let headline = SwiftUI.Font.headline
        /// Running text, row titles, fields. Body.
        static let body = SwiftUI.Font.body
        static let bodyMedium = SwiftUI.Font.body.weight(.medium)
        /// Second lines, descriptions. Subheadline.
        static let secondary = SwiftUI.Font.subheadline
        static let secondaryMedium = SwiftUI.Font.subheadline.weight(.medium)
        /// Section labels, small buttons, field labels. Footnote.
        static let label = SwiftUI.Font.footnote.weight(.medium)
        /// Metadata: dates, counts, board · due. Footnote.
        static let meta = SwiftUI.Font.footnote
        /// Badges, chips, keys. Caption 1 (Caption 2 is left to the system's tab bar).
        static let caption = SwiftUI.Font.caption.weight(.medium)
        static let captionRegular = SwiftUI.Font.caption

        /// A letter drawn into a shape (workspace tiles, initials): sized to the shape, not the text scale.
        static func mark(_ size: CGFloat) -> SwiftUI.Font { .custom(Geist.face(.medium), fixedSize: size) }

        // Older names, kept as aliases of the scale.
        static var titleLg: SwiftUI.Font { title }
        static var h1: SwiftUI.Font { displaySm }
        static var h2: SwiftUI.Font { title }
        static var h3: SwiftUI.Font { heading }
        static let h4 = headline
        static let cardTitle = headline
        static let bodySm = secondary
        static let labelSm = label
        static let section = label
        static let chip = caption
        static var metric: SwiftUI.Font { display }
        static var metricSm: SwiftUI.Font { displaySm }
    }

    // MARK: motion (tokens/motion.css): quick, damped, never bouncy
    enum Motion {
        static let instant = Animation.timingCurve(0.2, 0.8, 0.3, 1, duration: 0.08)
        static let fast = Animation.timingCurve(0.2, 0.8, 0.3, 1, duration: 0.14)
        static let normal = Animation.timingCurve(0.2, 0.8, 0.3, 1, duration: 0.2)
        static let slowOut = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.28)
        static let fadeOut = Animation.timingCurve(0.16, 1, 0.3, 1, duration: 0.14)
        /// Finger-driven moves (sheets, swipes, page changes): a critically damped spring.
        static let spring = Animation.spring(response: 0.32, dampingFraction: 1)
        static let pressScale: CGFloat = 0.96
        /// Press feedback: in at once on touch-down, back out on a damped spring on release (never
        /// bouncy, like the rest of the motion).
        static func press(_ down: Bool) -> Animation {
            down ? .timingCurve(0.2, 0.8, 0.3, 1, duration: 0.05) : spring
        }
    }
}

// MARK: - Elevation

enum TKShadow { case xs, sm, card, popover, dialog, navFloat, drag }

/// One elevation step's numbers. Light: wide, soft, very low opacity. Dark: a faint light hairline
/// lifts it, shadows go darker.
private struct TKShadowStyle {
    let radius: CGFloat, y: CGFloat, alpha: Double, ring: Double, tint: Color, dark: Bool
    init(_ level: TKShadow, dark: Bool) {
        let (r, y, a): (CGFloat, CGFloat, Double) = {
            switch level {
            case .xs: return (1, 1, dark ? 0.36 : 0.05)
            case .sm: return (7, 4, dark ? 0.4 : 0.07)
            case .card: return (15, 10, dark ? 0.42 : 0.07)
            case .popover: return (17, 14, dark ? 0.55 : 0.10)
            case .dialog: return (40, 36, dark ? 0.65 : 0.24)
            case .navFloat: return (20, 16, dark ? 0.5 : 0.12)
            case .drag: return (22, 20, dark ? 0.55 : 0.12)
            }
        }()
        radius = r; self.y = y; alpha = a; self.dark = dark
        ring = !dark ? 0 : (level == .xs ? 0 : level == .sm ? 0.05 : level == .card ? 0.06 : level == .dialog ? 0.1 : 0.08)
        tint = dark ? Color.black : TK.inkFixed
    }
}

private struct TKShadowModifier: ViewModifier {
    let level: TKShadow
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let s = TKShadowStyle(level, dark: scheme == .dark)
        content
            .overlay {
                if s.ring > 0 { RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(Color.white.opacity(s.ring)).allowsHitTesting(false) }
            }
            // Flatten first: a shadow on a container otherwise lands under every chip and row inside
            // it too. Only the panel's outer edge should cast one.
            .compositingGroup()
            // Dialogs and sheets: a deeper, layered shadow now that the scrim is light and unblurred.
            // Each shadow is an off-screen pass, so the extra layer is only added where it shows.
            .modifier(DialogDepth(on: level == .dialog, tint: s.tint, dark: s.dark))
            .shadow(color: s.tint.opacity(s.alpha), radius: s.radius, y: s.y)
    }
}

/// A panel's fill and shadow in one: the shadow is cast by the plain rounded shape behind the
/// content, so the content isn't flattened into an off-screen pass on every frame of a scroll.
private struct TKPanelShadow: ViewModifier {
    let level: TKShadow
    let fill: Color
    let radius: CGFloat
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        let s = TKShadowStyle(level, dark: scheme == .dark)
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            .overlay {
                if s.ring > 0 { shape.strokeBorder(Color.white.opacity(s.ring)).allowsHitTesting(false) }
            }
            .background {
                shape.fill(fill)
                    .modifier(DialogDepth(on: level == .dialog, tint: s.tint, dark: s.dark))
                    .shadow(color: s.tint.opacity(s.alpha), radius: s.radius, y: s.y)
            }
    }
}

private struct DialogDepth: ViewModifier {
    let on: Bool
    let tint: Color
    let dark: Bool
    func body(content: Content) -> some View {
        if on { content.shadow(color: tint.opacity(dark ? 0.4 : 0.12), radius: 12, y: 10) } else { content }
    }
}

extension View {
    func tkShadow(_ level: TKShadow) -> some View { modifier(TKShadowModifier(level: level)) }

    /// The panel's background `fill` in a rounded shape, casting the shadow. Prefer this to
    /// `.background(fill, in: shape).tkShadow(level)`: same look, far cheaper to scroll.
    func tkShadow(_ level: TKShadow, fill: Color, radius: CGFloat) -> some View {
        modifier(TKPanelShadow(level: level, fill: fill, radius: radius))
    }

    /// For a sideways-scrolling row of tabs or chips: the content fades out at an edge while there is
    /// more to scroll to that way, instead of being cut off hard.
    func tkEdgeFade(_ width: CGFloat = 28) -> some View {
        modifier(TKEdgeFade(width: width))
    }

    /// A control's height: `regular` on iPad and Mac, 44pt on iPhone (the size of every control there).
    func tkControlHeight(_ regular: CGFloat, fixed: Bool = false) -> some View {
        modifier(TKControlHeight(regular: regular, fixed: fixed))
    }

    /// Grows a small control's touch area by `inset` on each side (to about 44pt) without moving it.
    /// Use on a Button's label so the extra area belongs to the button.
    func tkHitArea(_ inset: CGFloat = 8) -> some View {
        padding(inset).contentShape(Rectangle()).padding(-inset)
    }

    /// Makes a control's touch area at least `side` square (44pt), centred on it, without changing its
    /// size or layout. Put it on a Button's label so the area belongs to the button. A bordered
    /// system button draws its bezel around the label, so this reaches past a bezel shorter than 44pt
    /// (iPad's) by the difference only.
    func tkTouchTarget(_ side: CGFloat = 44) -> some View {
        background { Color.clear.frame(minWidth: side, minHeight: side).contentShape(Rectangle()) }
    }

    /// A web card: white panel, hairline, optional padding. 8pt corners for cards and panels;
    /// pass `TK.R.list` (7) for lists and tables, as the web's DataTable and board lists.
    func tkCard(padding: CGFloat? = TK.cardPad, fill: Color = TK.surface, radius: CGFloat = TK.R.card) -> some View {
        self
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(padding ?? 0)
            .overlay { RoundedRectangle(cornerRadius: radius, style: .continuous).strokeBorder(TK.borderSubtle) }
            .tkShadow(.xs, fill: fill, radius: radius)
    }

    /// A row inside a card (--tk-row fill, 6–7pt corners).
    func tkRow(radius: CGFloat = TK.R.xxl) -> some View {
        background(TK.row, in: RoundedRectangle(cornerRadius: radius, style: .continuous))
    }

    /// Runs `animation` unless Reduce Motion is on.
    func tkAnimation<V: Equatable>(_ animation: Animation, value: V) -> some View {
        modifier(TKReducedMotion(animation: animation, value: value))
    }
}

private struct TKReducedMotion<V: Equatable>: ViewModifier {
    let animation: Animation
    let value: V
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View { content.animation(reduce ? nil : animation, value: value) }
}

/// `withAnimation` that respects Reduce Motion.
@MainActor func tkWithAnimation(_ animation: Animation = TK.Motion.normal, _ body: () -> Void) {
    if UIAccessibility.isReduceMotionEnabled { body() } else { withAnimation(animation, body) }
}


private struct TKEdgeFade: ViewModifier {
    let width: CGFloat
    @State private var lead = false
    @State private var trail = false

    func body(content: Content) -> some View {
        content
            .onScrollGeometryChange(for: [Bool].self) { g in
                [g.contentOffset.x + g.contentInsets.leading > 1,
                 g.contentOffset.x + g.containerSize.width < g.contentSize.width + g.contentInsets.trailing - 1]
            } action: { _, v in
                if lead != v[0] || trail != v[1] { tkWithAnimation(TK.Motion.fast) { lead = v[0]; trail = v[1] } }
            }
            .mask {
                HStack(spacing: 0) {
                    LinearGradient(colors: [.black.opacity(lead ? 0 : 1), .black], startPoint: .leading, endPoint: .trailing).frame(width: width)
                    Color.black
                    LinearGradient(colors: [.black, .black.opacity(trail ? 0 : 1)], startPoint: .leading, endPoint: .trailing).frame(width: width)
                }
                // Room above and below so lifted chips and shadows aren't masked.
                .padding(.vertical, -12)
            }
    }
}

private struct TKControlHeight: ViewModifier {
    let regular: CGFloat
    let fixed: Bool
    @Environment(\.horizontalSizeClass) private var hSize
    func body(content: Content) -> some View {
        let h = hSize == .compact ? max(regular, 44) : regular
        if fixed { content.frame(height: h) } else { content.frame(minHeight: h) }
    }
}

/// A page's title: the title style on a phone, the larger display size in the iPad's wide layout,
/// with the same tight spacing everywhere.
struct TKPageTitleStyle: ViewModifier {
    @Environment(\.horizontalSizeClass) private var hSize
    func body(content: Content) -> some View {
        content
            .font(hSize == .regular ? TK.Font.displaySm : TK.Font.title)
            .tracking(hSize == .regular ? -1.1 : -0.6)
    }
}

extension View {
    func tkPageTitle() -> some View { modifier(TKPageTitleStyle()) }
}

// MARK: - Task zoom

extension EnvironmentValues {
    /// Set on the iPhone's stacks: a task opens by growing out of the card that was tapped.
    @Entry var tkZoom: Namespace.ID? = nil
}

extension View {
    /// Marks a task's card (or row) as where its page grows from and shrinks back to.
    func tkZoomSource(_ key: String) -> some View { modifier(TKZoomSource(key: key)) }
    /// The task page's side of the zoom.
    func tkZoomDestination(_ key: String) -> some View { modifier(TKZoomDestination(key: key)) }
}

private struct TKZoomSource: ViewModifier {
    let key: String
    @Environment(\.tkZoom) private var ns
    func body(content: Content) -> some View {
        if let ns { content.matchedTransitionSource(id: key, in: ns) } else { content }
    }
}

private struct TKZoomDestination: ViewModifier {
    let key: String
    @Environment(\.tkZoom) private var ns
    @Environment(\.accessibilityReduceMotion) private var reduce
    func body(content: Content) -> some View {
        if let ns, !reduce { content.navigationTransition(.zoom(sourceID: key, in: ns)) } else { content }
    }
}
