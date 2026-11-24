import AppKit
import CoreImage.CIFilterBuiltins
import SwiftUI
import TaskeniKit

// Shared pieces of the Settings window and Workspace Settings: icon tiles, tags, copy rows, steps,
// the time zone picker, confirmations, errors and the demo guard. Ported from the iPhone/iPad
// app's Settings components and re-sized for the Mac (grouped forms, 13pt body, popovers).

// MARK: - Demo

/// Settings talks to Convex directly; with `--demo-data` there's no account, so pages show the
/// sample fixtures and actions say they aren't saved.
@MainActor
enum SettingsDemo {
    static var isOn: Bool {
        #if DEBUG
        return AppState.shared.isDemo
        #else
        return false
        #endif
    }

    /// Runs `work` unless this is the demo, where it shows that nothing is saved. Returns the
    /// error text when it fails.
    static func attempt(_ work: () async throws -> Void) async -> String? {
        if isOn {
            toast(String(localized: "Sample data: changes aren't saved."), icon: "info")
            return nil
        }
        do {
            try await work()
            return nil
        } catch {
            return errorText(error)
        }
    }

    static func toast(_ text: String, icon: String = "circle-check") {
        AppState.shared.toast = ToastMessage(text: text, icon: icon)
    }
}

/// Loads the account once (or the sample account in the demo).
@MainActor
enum SettingsLoader {
    static func load(force: Bool = false) async {
        #if DEBUG
        if SettingsDemo.isOn {
            if AccountStore.shared.me == nil { SettingsFixtures.loadAccount() }
            return
        }
        #endif
        if force || !AccountStore.shared.loaded { await AccountStore.shared.load() }
    }
}

/// Ends editing in whatever field has focus (the focus change saves it).
@MainActor
func endEditing() {
    NSApp.keyWindow?.makeFirstResponder(nil)
}

// MARK: - Rows

/// The tinted rounded tile System Settings puts beside each row, with a Lucide glyph.
struct SettingsTile: View {
    let icon: String
    var tone: String = "gray"
    @ScaledMetric(relativeTo: .body) private var side: CGFloat = 20

    var body: some View {
        let s = min(side, 36)
        Image(lucide: icon, size: s * 0.64, weight: 2)
            .foregroundStyle(Palette.inkFixed)
            .frame(width: s, height: s)
            .background(Tone.of(tone).solid, in: RoundedRectangle(cornerRadius: s * 0.26, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// A row's title beside its tile.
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

/// A small coloured chip ("Connected", "Read & write", a role).
struct SettingsTag: View {
    let text: String
    var tone: String = "gray"

    var body: some View {
        let t = Tone.of(tone)
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(t.ink)
            .padding(.horizontal, 7)
            .padding(.vertical, 2)
            .background(t.fill, in: Capsule())
            .fixedSize()
    }
}

/// A workspace role, as a chip.
struct SettingsRoleTag: View {
    let role: String

    static func label(_ role: String?) -> String {
        switch role {
        case "owner": String(localized: "Owner")
        case "admin": String(localized: "Admin")
        case "guest": String(localized: "Guest")
        default: String(localized: "Member")
        }
    }

    static func tone(_ role: String?) -> String {
        switch role {
        case "owner": "peach"
        case "admin": "lavender"
        case "guest": "yellow"
        default: "gray"
        }
    }

    var body: some View { SettingsTag(text: Self.label(role), tone: Self.tone(role)) }
}

/// A value to copy (a URL, a key, a command): shown selectable in monospace with a Copy button.
struct SettingsCopyRow: View {
    let label: String
    let value: String
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(label).font(.subheadline).foregroundStyle(Palette.secondary)
                Spacer()
                Button {
                    Clipboard.copy(value)
                    copied = true
                    Task {
                        try? await Task.sleep(for: .seconds(1.6))
                        copied = false
                    }
                } label: {
                    Label(copied ? "Copied" : "Copy", lucide: copied ? "check" : "copy")
                }
                .controlSize(.small)
                .help(Text("Copy \(label)"))
                .accessibilityLabel(copied ? String(localized: "Copied") : String(localized: "Copy \(label)"))
            }
            Text(value)
                .font(.callout.monospaced())
                .foregroundStyle(Palette.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }
}

/// Numbered instructions (Markdown **bold** allowed).
struct SettingsSteps: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(steps.enumerated()), id: \.element) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(i + 1).")
                        .font(.body.monospacedDigit().weight(.semibold))
                        .foregroundStyle(Palette.secondary)
                    Text((try? AttributedString(markdown: step)) ?? AttributedString(step))
                        .foregroundStyle(Palette.ink)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.vertical, 2)
    }
}

/// A title with a detail line below it, for toggles and rows.
struct SettingsTwoLine: View {
    let title: String
    let detail: String?

    init(_ title: String, detail: String?) {
        self.title = title
        self.detail = detail
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).foregroundStyle(Palette.ink)
            if let detail, !detail.isEmpty {
                Text(detail).font(.subheadline).foregroundStyle(Palette.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }
}

/// A button that shows a spinner beside it while its work runs.
struct SettingsActionButton: View {
    let title: String
    var icon: String? = nil
    var role: ButtonRole? = nil
    var working = false
    let action: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            Button(role: role, action: action) {
                if let icon { Label(title, lucide: icon) } else { Text(title) }
            }
            .disabled(working)
            if working { ProgressView().controlSize(.small) }
        }
    }
}

enum SettingsDates {
    /// "2 hours ago", or "never".
    static func relative(_ ms: Double?) -> String {
        guard let ms, ms > 0 else { return String(localized: "never") }
        return Date(ms: ms).formatted(.relative(presentation: .named))
    }

    static func day(_ ms: Double?) -> String {
        guard let ms, ms > 0 else { return "" }
        return Date(ms: ms).formatted(date: .abbreviated, time: .omitted)
    }

    static func dayTime(_ ms: Double?) -> String {
        guard let ms, ms > 0 else { return "" }
        return Date(ms: ms).formatted(date: .abbreviated, time: .shortened)
    }
}

// MARK: - Time zones

/// "Time Zone   London  [Change…]": a popover with a searchable list of every time zone.
struct SettingsTimeZoneRow: View {
    @Binding var selection: String
    var disabled = false
    @State private var picking = false

    var body: some View {
        LabeledContent("Time Zone") {
            HStack(spacing: 8) {
                Text(Self.label(selection)).foregroundStyle(Palette.secondary)
                Button("Change…") { picking = true }
                    .disabled(disabled)
                    .debugModal(delay: 1.5) { if $0 == "settings.timeZone", DebugModal.once($0) { picking = true } }
                    .popover(isPresented: $picking, arrowEdge: .trailing) {
                        SettingsTimeZonePicker(selection: $selection)
                            .frame(width: 300, height: 380)
                    }
                    .accessibilityIdentifier("settings.timezone.change")
            }
        }
    }

    static func label(_ id: String) -> String {
        guard !id.isEmpty else { return String(localized: "Not set") }
        return id.split(separator: "/").last.map { $0.replacingOccurrences(of: "_", with: " ") } ?? id
    }
}

/// Every time zone, filtered by a search field; Return picks the first match.
struct SettingsTimeZonePicker: View {
    @Binding var selection: String
    @State private var query = ""
    @State private var highlighted: String?
    @FocusState private var searchFocused: Bool
    @Environment(\.dismiss) private var dismiss

    private static let all = TimeZone.knownTimeZoneIdentifiers.sorted()

    private var shown: [String] {
        let q = query.trimmingCharacters(in: .whitespaces).lowercased()
        guard !q.isEmpty else { return Self.all }
        return Self.all.filter { $0.lowercased().replacingOccurrences(of: "_", with: " ").contains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Search Time Zones", text: $query)
                .textFieldStyle(.roundedBorder)
                .focused($searchFocused)
                .onSubmit { if let first = shown.first { pick(first) } }
                .padding(10)
            Divider()
            List(selection: $highlighted) {
                ForEach(shown, id: \.self) { id in
                    HStack {
                        VStack(alignment: .leading, spacing: 1) {
                            Text(SettingsTimeZoneRow.label(id))
                            Text(id.replacingOccurrences(of: "_", with: " ")).font(.subheadline).foregroundStyle(Palette.secondary)
                        }
                        Spacer()
                        if id == selection { Image(lucide: "check", size: 14).foregroundStyle(Palette.accent) }
                    }
                    .tag(id)
                    .accessibilityAddTraits(id == selection ? .isSelected : [])
                }
            }
            .listStyle(.plain)
            .onChange(of: highlighted) { _, id in if let id { pick(id) } }
        }
        .onAppear { searchFocused = true }
    }

    private func pick(_ id: String) {
        selection = id
        dismiss()
    }
}

// MARK: - Confirmations and errors

/// A destructive (or important) question before acting; with `field`, the person types into it
/// (a code, a name) and `run` gets the text.
struct SettingsConfirm: Identifiable {
    let id = UUID()
    var title: String
    var message: String
    var action: String
    var destructive = true
    var field: String? = nil
    var run: @MainActor (String) -> Void
}

extension View {
    func settingsConfirm(_ item: Binding<SettingsConfirm?>) -> some View {
        modifier(SettingsConfirmModifier(item: item))
    }

    /// An error alert: what happened, with OK.
    func settingsError(_ text: Binding<String?>, title: String = String(localized: "Something went wrong")) -> some View {
        alert(title, isPresented: Binding(get: { text.wrappedValue != nil }, set: { if !$0 { text.wrappedValue = nil } })) {
            Button("OK", role: .cancel) {}
        } message: {
            Text(text.wrappedValue ?? "")
        }
    }

    /// The look of every settings page: a grouped form on Taskeni's background, titled.
    func settingsPage(_ title: String) -> some View {
        formStyle(.grouped)
            .groupedPage()
            .navigationTitle(title)
    }
}

private struct SettingsConfirmModifier: ViewModifier {
    @Binding var item: SettingsConfirm?
    @State private var text = ""

    func body(content: Content) -> some View {
        let showsField = item?.field != nil
        content
            .confirmationDialog(item?.title ?? "", isPresented: Binding(get: { item != nil && !showsField }, set: { if !$0 { item = nil } }), titleVisibility: .visible, presenting: item) { c in
                Button(c.action, role: c.destructive ? .destructive : nil) { c.run("") }
                Button("Cancel", role: .cancel) {}
            } message: { c in
                Text(c.message)
            }
            .alert(item?.title ?? "", isPresented: Binding(get: { item != nil && showsField }, set: { if !$0 { item = nil; text = "" } }), presenting: item) { c in
                TextField(c.field ?? "", text: $text)
                    .autocorrectionDisabled()
                Button(c.action, role: c.destructive ? .destructive : nil) {
                    let typed = text
                    text = ""
                    c.run(typed)
                }
                Button("Cancel", role: .cancel) { text = "" }
            } message: { c in
                Text(c.message)
            }
    }
}

// MARK: - Files

@MainActor
enum SettingsFiles {
    /// Asks where to save `file` (an export written to a temporary folder) and moves it there.
    /// Returns the saved location, or nil if cancelled.
    @discardableResult
    static func save(_ file: URL, types: [String] = []) -> URL? {
        let panel = NSSavePanel()
        panel.nameFieldStringValue = file.lastPathComponent
        panel.canCreateDirectories = true
        guard panel.runModal() == .OK, let dest = panel.url else { return nil }
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.copyItem(at: file, to: dest)
            return dest
        } catch {
            return nil
        }
    }

    /// Writes `data` to a file the person picks.
    @discardableResult
    static func save(_ data: Data, name: String) -> URL? {
        let tmp = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        guard (try? data.write(to: tmp)) != nil else { return nil }
        return save(tmp)
    }
}

// MARK: - QR code

enum SettingsQRCode {
    /// A crisp QR code for `text` (error correction M), or nil.
    static func image(_ text: String) -> NSImage? {
        let filter = CIFilter.qrCodeGenerator()
        filter.message = Data(text.utf8)
        filter.correctionLevel = "M"
        guard let output = filter.outputImage?.transformed(by: CGAffineTransform(scaleX: 8, y: 8)),
              let cg = CIContext().createCGImage(output, from: output.extent) else { return nil }
        return NSImage(cgImage: cg, size: NSSize(width: output.extent.width / 2, height: output.extent.height / 2))
    }
}
