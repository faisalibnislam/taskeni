import CoreImage.CIFilterBuiltins
import SwiftUI
import TaskeniKit

/// A settings row: a coloured symbol tile, a title, and an optional value on the right.
struct SettingsLabel: View {
    let title: String
    let icon: String
    var tone: String = "gray"
    var value: String? = nil
    /// The trailing glyph: a chevron for pages, an arrow for links out, none inside pickers.
    var accessory: String? = "chevron-right"
    @Environment(\.tkNativeRows) private var nativeRows

    var body: some View {
        let t = Tone.of(tone)
        // In a native grouped form the navigation link draws its own chevron.
        let accessory = nativeRows && accessory == "chevron-right" ? nil : accessory
        HStack(spacing: 12) {
            TKIcon(TKIconLibrary.lucide(icon, fallback: "settings"), size: 16)
                .foregroundStyle(t.fg)
                .frame(width: 30, height: 30)
                .background(t.bg, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
                .accessibilityHidden(true)
            Text(title).foregroundStyle(TK.ink)
            Spacer(minLength: 8)
            if let value { Text(value).foregroundStyle(TK.ink3).lineLimit(1) }
            if let accessory { TKIcon(accessory, size: 14).foregroundStyle(TK.ink3).accessibilityHidden(true) }
        }
    }
}

extension EnvironmentValues {
    /// True inside a native grouped form (iPhone Settings), where links draw their own chevron.
    @Entry var tkNativeRows = false
}

/// A row that opens another page: its title, an optional value, and a chevron.
struct SettingsNavRow: View {
    let title: String
    var value: String? = nil
    @Environment(\.tkNativeRows) private var nativeRows

    var body: some View {
        HStack(spacing: 8) {
            Text(title).foregroundStyle(TK.ink)
            Spacer(minLength: 8)
            if let value { Text(value).foregroundStyle(TK.ink2).lineLimit(1) }
            if !nativeRows { TKIcon("chevron-right", size: 14).foregroundStyle(TK.ink3).accessibilityHidden(true) }
        }
        .contentShape(Rectangle())
    }
}

/// A group's numbers side by side (members, invited, boards…), instead of a row each.
struct SettingsStats: View {
    let items: [(value: Int, label: String)]

    var body: some View {
        HStack(spacing: 0) {
            // Labels are unique within a group (members, invited, boards…), so they key the cells.
            ForEach(items, id: \.label) { item in
                VStack(spacing: 2) {
                    Text("\(item.value)").font(TK.Font.heading).monospacedDigit().foregroundStyle(TK.ink)
                    Text(item.label).font(TK.Font.meta).foregroundStyle(TK.ink2).lineLimit(1).minimumScaleFactor(0.85)
                }
                .frame(maxWidth: .infinity)
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 12)
    }
}

/// A settings page under the system navigation bar. Pushed pages (and every page on a phone) get
/// their title in the bar, with the system back button and back swipe. iPad's Settings tabs
/// already name the page, so nothing is added there.
struct SettingsPage: ViewModifier {
    let title: String
    @Environment(\.isPresented) private var pushed
    @Environment(\.horizontalSizeClass) private var hSize

    func body(content: Content) -> some View {
        // Part of the page's end stays clear: the system scrolls a focused field only to the
        // keyboard's edge, which left a row's lower half behind it.
        if pushed || hSize != .regular {
            content
                .formStyle(WebFormStyle())
                .safeAreaPadding(.bottom, 24)
                .tkPage()
                .navigationTitle(title)
                .toolbarTitleDisplayMode(pushed ? .inline : .automatic)
        } else {
            content.safeAreaPadding(.bottom, 24).tkPage()
        }
    }
}

extension View {
    func settingsPage(_ title: String) -> some View { modifier(SettingsPage(title: title)) }

    /// Shows a thrown error's message in an alert. Pass a `title` naming what failed when the page
    /// has one kind of action ("Couldn't save the change"); the default covers mixed pages.
    func errorAlert(_ message: Binding<String?>, title: String = "Something went wrong") -> some View {
        tkAlert(message, title: title)
    }
}

func errorText(_ error: Error) -> String {
    (error as? LocalizedError)?.errorDescription ?? error.localizedDescription
}

/// Every time zone, searchable, with the current offset.
struct TimeZonePicker: View {
    let title: String
    @Binding var selection: String
    @Environment(\.dismiss) private var dismiss
    @State private var query = ""

    /// One zone's row text, built once: ~600 zones, each with a localized name.
    private struct Zone {
        let id: String
        let label: String
        let offset: String
    }

    /// Built on first use and kept: filtering then only compares prebuilt strings.
    private static let all: [Zone] = TimeZone.knownTimeZoneIdentifiers.sorted().map {
        Zone(id: $0, label: label($0), offset: offset($0))
    }

    var body: some View {
        let shown = query.isEmpty ? Self.all : Self.all.filter { $0.label.localizedCaseInsensitiveContains(query) }
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(shown, id: \.id) { zone in
                    let selected = zone.id == selection
                    VStack(spacing: 0) {
                        Button {
                            Haptics.select()
                            selection = zone.id
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(zone.label).font(TK.Font.body).foregroundStyle(TK.ink)
                                    Text(zone.offset).font(TK.Font.meta).foregroundStyle(TK.ink3)
                                }
                                Spacer()
                                if selected { TKIcon("check", size: 16).foregroundStyle(TK.ink) }
                            }
                            .padding(.horizontal, 16)
                            .frame(minHeight: 52)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(TKRowPressStyle(radius: 0))
                        .accessibilityAddTraits(selected ? .isSelected : [])
                        Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.leading, 16)
                    }
                }
            }
            .tkCard(padding: 0)
            .padding(.horizontal, TK.pagePad)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .tkHeaderBar {
            TKSearchField(placeholder: "City or region", text: $query)
                .padding(.horizontal, TK.pagePad)
                .padding(.vertical, 8)
        }
        .settingsPage(title)
    }

    static func label(_ id: String) -> String {
        id.replacingOccurrences(of: "_", with: " ").replacingOccurrences(of: "/", with: " / ")
    }

    static func offset(_ id: String) -> String {
        guard let tz = TimeZone(identifier: id) else { return "" }
        let secs = tz.secondsFromGMT()
        let h = abs(secs) / 3600, m = abs(secs) % 3600 / 60
        let name = tz.localizedName(for: .generic, locale: .current) ?? ""
        return "GMT\(secs < 0 ? "−" : "+")\(h)\(m > 0 ? String(format: ":%02d", m) : "") · \(name)"
    }
}

/// A row that opens the time zone list.
struct TimeZoneRow: View {
    let title: String
    @Binding var selection: String
    var disabled = false

    var body: some View {
        NavigationLink {
            TimeZonePicker(title: title, selection: $selection)
        } label: {
            LabeledContent(title, value: TimeZonePicker.label(selection).components(separatedBy: " / ").last ?? selection)
        }
        .disabled(disabled)
    }
}

enum QRCode {
    static func image(_ text: String) -> PlatformImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let out = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cg = CIContext().createCGImage(out, from: out.extent) else { return nil }
        #if os(iOS)
        return PlatformImage(cgImage: cg)
        #else
        return PlatformImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
        #endif
    }
}

/// A role chip: Owner, Admin, Member, Guest.
struct RoleTag: View {
    let role: String
    var body: some View {
        let tone = Tone.of(role == "owner" ? "orange" : role == "admin" ? "teal" : role == "guest" ? "lavender" : "gray")
        Text(Self.label(role))
            .font(TK.Font.label)
            .foregroundStyle(tone.fg)
            .padding(.horizontal, 8)
            .frame(height: 22)
            .background(tone.bg, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
    }

    static func label(_ role: String) -> String {
        switch role {
        case "owner": return "Owner"
        case "admin": return "Admin"
        case "guest": return "Guest"
        default: return "Member"
        }
    }
}

/// The workspace's picture, or its first letter on a tile.
struct WorkspaceTile: View {
    let name: String
    var avatar: String?
    var size: CGFloat = 32

    var body: some View {
        Group {
            if let avatar, let ui = Self.decode(avatar) {
                Image(platformImage: ui).resizable().scaledToFill()
            } else {
                Text(String(name.prefix(1)).uppercased())
                    .font(TK.Font.mark(size * 0.45))
                    .foregroundStyle(Theme.onAction)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.action)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: TK.R.tile(size), style: .continuous))
        .accessibilityHidden(true)
    }

    /// Decoded once per picture: the tile sits in the top bar of every page.
    static func decode(_ dataURL: String) -> PlatformImage? {
        let key = cacheKey(dataURL)
        if let hit = cache.object(forKey: key) { return hit }
        guard dataURL.hasPrefix("data:"), let comma = dataURL.firstIndex(of: ","),
              let data = Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...])),
              let image = PlatformImage(data: data) else { return nil }
        cache.setObject(image, forKey: key, cost: data.count)
        return image
    }

    /// A short key for a picture: the URL's byte length, its hash and its tail, instead of the
    /// whole base64 string (tens of kilobytes) held a second time as the key.
    private static func cacheKey(_ dataURL: String) -> NSString {
        "\(dataURL.utf8.count):\(dataURL.hashValue):\(dataURL.suffix(24))" as NSString
    }

    nonisolated(unsafe) private static let cache: NSCache<NSString, PlatformImage> = {
        let cache = NSCache<NSString, PlatformImage>()
        cache.countLimit = 64
        cache.totalCostLimit = 8 * 1024 * 1024
        return cache
    }()
}

extension Date {
    init(ms: Double) { self.init(timeIntervalSince1970: ms / 1000) }
}

/// Where a page action sits and how it looks: Cancel quiet on the left, the main action ink.
enum SettingsActionKind { case cancellationAction, confirmationAction, primaryAction }

/// One action in a page's navigation bar: Cancel in the cancellation slot, the main action in the
/// confirmation slot, styled by the system. `hidesUntilEnabled` keeps a Save out of sight until
/// there's something to save, instead of a greyed-out button sitting there.
struct SettingsAction<Content: View>: ToolbarContent {
    let kind: SettingsActionKind
    var hidesUntilEnabled = false
    @ViewBuilder let content: () -> Content

    init(_ kind: SettingsActionKind, hidesUntilEnabled: Bool = false, @ViewBuilder content: @escaping () -> Content) {
        self.kind = kind
        self.hidesUntilEnabled = hidesUntilEnabled
        self.content = content
    }

    var body: some ToolbarContent {
        ToolbarItem(placement: placement) {
            HidesWhenDisabled(on: hidesUntilEnabled, content: content)
        }
    }

    private var placement: ToolbarItemPlacement {
        switch kind {
        case .cancellationAction: .cancellationAction
        case .confirmationAction: .confirmationAction
        case .primaryAction: .primaryAction
        }
    }
}

/// A Save that only shows once it can be used.
private struct HidesWhenDisabled<C: View>: View {
    let on: Bool
    @ViewBuilder let content: () -> C
    @Environment(\.isEnabled) private var enabled
    var body: some View {
        content().opacity(on && !enabled ? 0 : 1)
    }
}

/// DS.Button md: ink for the main action, subtle for Cancel.
struct SettingsActionStyle: ButtonStyle {
    let primary: Bool
    var hidesWhenDisabled = false
    @Environment(\.isEnabled) private var enabled
    @Environment(\.settingsActionsInHeader) private var inHeader

    func makeBody(configuration: Configuration) -> some View {
        TKHover { hovered in body(configuration, hovered: hovered) }
    }

    private func body(_ configuration: Configuration, hovered: Bool) -> some View {
        let pressed = configuration.isPressed
        let p = pressed || hovered
        let shape = RoundedRectangle(cornerRadius: inHeader ? 18 : TK.R.lg, style: .continuous)
        let hidden = hidesWhenDisabled && !enabled
        return configuration.label
            .font(TK.Font.bodyMedium)
            .lineLimit(1)
            .foregroundStyle(primary ? TK.onAccent : (p ? TK.ink : TK.ink2))
            .padding(.horizontal, inHeader ? (primary ? 16 : 10) : 16)
            .frame(minHeight: inHeader ? 36 : 40)
            .background(primary ? (p ? TK.accentPressed : TK.accent) : (p ? TK.hover : .clear), in: shape)
            .contentShape(shape)
            // Header buttons keep a 44pt target around the smaller pill.
            .frame(minHeight: 44)
            .contentShape(Rectangle())
            .tkPressEffect(pressed)
            .opacity(hidden ? 0 : enabled ? 1 : 0.45)
            .allowsHitTesting(!hidden)
            .accessibilityHidden(hidden)
            .tkAnimation(TK.Motion.normal, value: hidden)
    }
}

extension View {
    /// The page's actions in its navigation bar (see `SettingsAction`).
    func settingsActions<A: ToolbarContent>(@ToolbarContentBuilder _ actions: () -> A) -> some View {
        toolbar { actions() }
    }
}

extension EnvironmentValues {
    @Entry var settingsActionsInHeader = false
}

/// A row that folds its content open and shut (the web's expandable setup steps).
struct TKDisclosure<Content: View>: View {
    let title: String
    @ViewBuilder let content: () -> Content
    @State private var open = false

    init(_ title: String, @ViewBuilder content: @escaping () -> Content) {
        self.title = title
        self.content = content
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Button {
                tkWithAnimation(TK.Motion.normal) { open.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Text(title).foregroundStyle(TK.ink)
                    Spacer()
                    TKIcon("chevron-down", size: 14).foregroundStyle(TK.ink3).rotationEffect(.degrees(open ? 180 : 0))
                }
                .frame(minHeight: 44)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityValue(open ? "Expanded" : "Collapsed")
            if open { content() }
        }
    }
}

extension View {
    /// A settings form (invite, create a token, change password) as its own full page over this
    /// one, in the web form style, instead of an iOS card sheet.
    /// A form or page of its own over the current one: a full-height sheet on iPhone, a form sheet
    /// on iPad. It used to be a full-screen cover, which can't be swiped away and on iPad filled
    /// the screen for a three-field form; with its Back button it looked like a pushed page that
    /// ignored the back swipe.
    func tkPageCover<C: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> C) -> some View {
        sheet(isPresented: isPresented) {
            content().modifier(TKPageSheet())
        }
    }

    func tkPageCover<Item: Identifiable, C: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> C) -> some View {
        sheet(item: item) { value in
            content(value).modifier(TKPageSheet())
        }
    }
}

/// How `tkPageCover` presents its page.
private struct TKPageSheet: ViewModifier {
    func body(content: Content) -> some View {
        // A system sheet with the web's form on the sage page, and the web's dialog corner.
        content
            .formStyle(WebFormStyle())
            .background(TK.page.ignoresSafeArea())
            .presentationDetents([.large])
            .presentationSizing(.form)
            .presentationCornerRadius(TK.R.dialog)
    }
}

/// A number with − and + (the web's number input), for limits and day counts.
struct TKStepper: View {
    let title: String
    @Binding var value: Int
    let range: ClosedRange<Int>

    init(_ title: String, value: Binding<Int>, in range: ClosedRange<Int>) {
        self.title = title
        _value = value
        self.range = range
    }

    var body: some View {
        HStack(spacing: 12) {
            Text(title).foregroundStyle(TK.ink)
            Spacer(minLength: 8)
            HStack(spacing: 0) {
                step("minus-sign", -1, enabled: value > range.lowerBound)
                Rectangle().fill(TK.border).frame(width: 1, height: 20)
                step("plus", 1, enabled: value < range.upperBound)
            }
            // The pill stays 34pt tall; each half's tap area is the full 44pt row.
            .background {
                RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous)
                    .fill(TK.surface)
                    .overlay { RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.border) }
                    .frame(height: Self.pillHeight)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(title)
        .accessibilityAdjustableAction { d in
            if d == .increment, value < range.upperBound { value += 1 }
            if d == .decrement, value > range.lowerBound { value -= 1 }
        }
    }

    private func step(_ icon: String, _ by: Int, enabled: Bool) -> some View {
        Button {
            Haptics.select()
            value = min(range.upperBound, max(range.lowerBound, value + by))
        } label: {
            Group {
                if icon == "minus-sign" { Rectangle().frame(width: 12, height: 1.5) } else { TKIcon("plus", size: 15) }
            }
            .foregroundStyle(enabled ? TK.ink : TK.disabled)
            .frame(width: 44, height: 44)
            .contentShape(Rectangle())
        }
        .buttonStyle(StepPressStyle(height: Self.pillHeight))
        .disabled(!enabled)
    }

    private static let pillHeight: CGFloat = 34
}

/// The stepper half's pressed fill, drawn only inside the 34pt pill though the button is 44pt.
private struct StepPressStyle: ButtonStyle {
    let height: CGFloat
    func makeBody(configuration: Configuration) -> some View {
        TKHover { hovered in
            configuration.label.animation(TK.Motion.highlight(configuration.isPressed)) {
                $0.background {
                    RoundedRectangle(cornerRadius: TK.R.md, style: .continuous)
                        .fill(configuration.isPressed || hovered ? TK.hover : .clear)
                        .frame(height: height)
                }
            }
        }
    }
}
