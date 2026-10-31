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

    var body: some View {
        let t = Tone.of(tone)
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

/// A settings page: no system navigation bar. Pushed pages get back and the title; on a phone, a
/// section's own page (Members) gets the top bar and the title; sheets get the title. iPad's
/// Settings tabs already name the page, so nothing is added there.
struct SettingsPage: ViewModifier {
    let title: String
    @Environment(\.isPresented) private var pushed
    @Environment(\.horizontalSizeClass) private var hSize
    @Environment(\.tkSettingsSection) private var sectionRoot

    func body(content: Content) -> some View {
        let showsHeader = pushed || hSize != .regular
        content
            .tkPage()
            .safeAreaInset(edge: .top, spacing: 0) {
                if showsHeader {
                    VStack(alignment: .leading, spacing: 4) {
                        if pushed { TKBackButton(title: "Back") }
                        Text(title)
                            .font(TK.Font.titleLg)
                            .tracking(-0.6)
                            .foregroundStyle(TK.ink)
                            .accessibilityAddTraits(.isHeader)
                    }
                    .padding(.horizontal, hSize == .regular ? 32 : TK.pagePad)
                    .padding(.top, pushed ? 4 : 12)
                    .padding(.bottom, 4)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(TK.page)
                }
            }
            .tkTopBar(if: sectionRoot && !pushed && hSize != .regular)
    }
}

extension EnvironmentValues {
    /// True on a page shown as an app section (Members from More), not inside Settings.
    @Entry var tkSettingsSection = false
}

extension View {
    func settingsPage(_ title: String) -> some View { modifier(SettingsPage(title: title)) }

    /// Shows a thrown error's message in an alert.
    func errorAlert(_ message: Binding<String?>) -> some View {
        tkAlert(message)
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

    private static let all = TimeZone.knownTimeZoneIdentifiers.sorted()

    var body: some View {
        let shown = query.isEmpty ? Self.all : Self.all.filter { Self.label($0).localizedCaseInsensitiveContains(query) }
        ScrollView {
            LazyVStack(spacing: 0) {
                ForEach(shown, id: \.self) { id in
                    Button {
                        Haptics.select()
                        selection = id
                        dismiss()
                    } label: {
                        HStack {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(Self.label(id)).font(TK.Font.body).foregroundStyle(TK.ink)
                                Text(Self.offset(id)).font(TK.Font.meta).foregroundStyle(TK.ink3)
                            }
                            Spacer()
                            if id == selection { TKIcon("check", size: 16).foregroundStyle(TK.ink).accessibilityLabel("Selected") }
                        }
                        .padding(.horizontal, 16)
                        .frame(minHeight: 52)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(TKRowPressStyle(radius: 0))
                    Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.leading, 16)
                }
            }
            .tkCard(padding: 0)
            .padding(.horizontal, TK.pagePad)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
        .safeAreaInset(edge: .top, spacing: 0) {
            TKSearchField(placeholder: "City or region", text: $query)
                .padding(.horizontal, TK.pagePad)
                .padding(.vertical, 8)
                .background(TK.page)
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
            .font(TK.Font.of(12, .medium, .caption))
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
                    .font(.system(size: size * 0.45, weight: .semibold))
                    .foregroundStyle(Theme.onAction)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Theme.action)
            }
        }
        .frame(width: size, height: size)
        .clipShape(RoundedRectangle(cornerRadius: size * 0.22, style: .continuous))
        .accessibilityHidden(true)
    }

    /// Decoded once per picture: the tile sits in the top bar of every page.
    static func decode(_ dataURL: String) -> PlatformImage? {
        if let hit = cache.object(forKey: dataURL as NSString) { return hit }
        guard dataURL.hasPrefix("data:"), let comma = dataURL.firstIndex(of: ","),
              let image = Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...])).flatMap(PlatformImage.init(data:)) else { return nil }
        cache.setObject(image, forKey: dataURL as NSString)
        return image
    }
    nonisolated(unsafe) private static let cache = NSCache<NSString, PlatformImage>()
}

extension Date {
    init(ms: Double) { self.init(timeIntervalSince1970: ms / 1000) }
}

/// Where a page action sits and how it looks: Cancel quiet on the left, the main action ink.
enum SettingsActionKind { case cancellationAction, confirmationAction, primaryAction }

/// One action in a page's action bar (what the toolbar held before the navigation bar went).
struct SettingsAction<Content: View>: View {
    let kind: SettingsActionKind
    @ViewBuilder let content: () -> Content

    init(_ kind: SettingsActionKind, @ViewBuilder content: @escaping () -> Content) {
        self.kind = kind
        self.content = content
    }

    var body: some View {
        content().buttonStyle(SettingsActionStyle(primary: kind != .cancellationAction))
    }
}

/// DS.Button md: ink for the main action, subtle for Cancel.
struct SettingsActionStyle: ButtonStyle {
    let primary: Bool
    @Environment(\.isEnabled) private var enabled

    func makeBody(configuration: Configuration) -> some View {
        TKHover { hovered in body(configuration, hovered: hovered) }
    }

    private func body(_ configuration: Configuration, hovered: Bool) -> some View {
        let pressed = configuration.isPressed
        let p = pressed || hovered
        let shape = RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous)
        return configuration.label
            .font(TK.Font.of(14, .medium, .subheadline))
            .lineLimit(1)
            .foregroundStyle(primary ? TK.onAccent : (p ? TK.ink : TK.ink2))
            .padding(.horizontal, 16)
            .frame(minHeight: 40)
            .background(primary ? (p ? TK.accentPressed : TK.accent) : (p ? TK.hover : .clear), in: shape)
            .contentShape(shape)
            .scaleEffect(pressed ? TK.Motion.pressScale : 1)
            .opacity(enabled ? 1 : 0.45)
            .animation(TK.Motion.press(pressed), value: pressed)
    }
}

extension View {
    /// The page's actions in a bar pinned to the bottom (the web's form footer): Cancel, then the
    /// main action on the right.
    func settingsActions<A: View>(@ViewBuilder _ actions: () -> A) -> some View {
        safeAreaInset(edge: .bottom, spacing: 0) {
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                actions()
            }
            .padding(.horizontal, TK.pagePad)
            .padding(.vertical, 10)
            .background(alignment: .top) {
                Rectangle().fill(TK.page).overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                    .ignoresSafeArea()
            }
        }
    }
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
        VStack(alignment: .leading, spacing: 10) {
            Button {
                tkWithAnimation(TK.Motion.normal) { open.toggle() }
            } label: {
                HStack(spacing: 8) {
                    Text(title).foregroundStyle(TK.ink)
                    Spacer()
                    TKIcon("chevron-down", size: 14).foregroundStyle(TK.ink3).rotationEffect(.degrees(open ? 180 : 0))
                }
                .frame(minHeight: 36)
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
    func tkPageCover<C: View>(isPresented: Binding<Bool>, @ViewBuilder content: @escaping () -> C) -> some View {
        fullScreenCover(isPresented: isPresented) {
            content().formStyle(WebFormStyle()).background(TK.page.ignoresSafeArea())
        }
    }

    func tkPageCover<Item: Identifiable, C: View>(item: Binding<Item?>, @ViewBuilder content: @escaping (Item) -> C) -> some View {
        fullScreenCover(item: item) { value in
            content(value).formStyle(WebFormStyle()).background(TK.page.ignoresSafeArea())
        }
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
        HStack(spacing: 10) {
            Text(title).foregroundStyle(TK.ink)
            Spacer(minLength: 8)
            HStack(spacing: 0) {
                step("minus-sign", -1, enabled: value > range.lowerBound)
                Rectangle().fill(TK.border).frame(width: 1, height: 20)
                step("plus", 1, enabled: value < range.upperBound)
            }
            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(TK.border))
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
            .frame(width: 40, height: 34)
            .contentShape(Rectangle())
        }
        .buttonStyle(TKRowPressStyle(radius: TK.R.md))
        .disabled(!enabled)
    }
}
