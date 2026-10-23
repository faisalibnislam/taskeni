import CoreImage.CIFilterBuiltins
import SwiftUI
import TaskeniKit

/// A settings row: a coloured symbol tile, a title, and an optional value on the right.
struct SettingsLabel: View {
    let title: String
    let icon: String
    var tone: String = "gray"
    var value: String? = nil

    var body: some View {
        let t = Tone.of(tone)
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.geist(.subheadline).weight(.semibold))
                .foregroundStyle(t.fg)
                .frame(width: 30, height: 30)
                .background(t.bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                .accessibilityHidden(true)
            Text(title).foregroundStyle(Theme.ink)
            if let value {
                Spacer(minLength: 8)
                Text(value).foregroundStyle(Theme.ink3).lineLimit(1)
            }
        }
    }
}

/// The standard Settings page look: grouped rows on the app background.
struct SettingsPage: ViewModifier {
    let title: String
    func body(content: Content) -> some View {
        content
            #if os(macOS)
            .formStyle(.grouped)
            #endif
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(title)
            .inlineTitle()
    }
}

extension View {
    func settingsPage(_ title: String) -> some View { modifier(SettingsPage(title: title)) }

    /// Shows a thrown error's message in an alert.
    func errorAlert(_ message: Binding<String?>) -> some View {
        alert("Something went wrong", isPresented: Binding(get: { message.wrappedValue != nil }, set: { if !$0 { message.wrappedValue = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(message.wrappedValue ?? "")
        }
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
        List(shown, id: \.self) { id in
            Button {
                selection = id
                dismiss()
            } label: {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(Self.label(id)).foregroundStyle(Theme.ink)
                        Text(Self.offset(id)).font(.geist(.caption)).foregroundStyle(Theme.ink3)
                    }
                    Spacer()
                    if id == selection { Image(systemName: "checkmark").foregroundStyle(Theme.ink).accessibilityLabel("Selected") }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .searchable(text: $query, placement: .alwaysVisibleSearch, prompt: "City or region")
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
            .font(.geist(.caption).weight(.semibold))
            .foregroundStyle(tone.fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(tone.bg, in: Capsule())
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

    static func decode(_ dataURL: String) -> PlatformImage? {
        guard dataURL.hasPrefix("data:"), let comma = dataURL.firstIndex(of: ",") else { return nil }
        return Data(base64Encoded: String(dataURL[dataURL.index(after: comma)...])).flatMap(PlatformImage.init(data:))
    }
}

extension Date {
    init(ms: Double) { self.init(timeIntervalSince1970: ms / 1000) }
}
