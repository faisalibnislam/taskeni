import SwiftUI
import TaskeniKit

/// The settings pages' own building blocks (features/settings/shared.jsx, features/ui.jsx).

/// Two views side by side when they fit, the second under the first when they don't: the web's
/// `flex-wrap` rows. `basis` is the least the first needs; `box` gives the second a fixed width.
struct WrapPair: Layout {
    var basis: CGFloat = 240
    var gap: CGFloat = 12
    var lineGap: CGFloat = 12
    var box: CGFloat?
    var top = false

    private func plan(_ width: CGFloat, _ subviews: Subviews) -> (single: Bool, a: CGSize, b: CGSize) {
        let a = subviews[0]
        guard subviews.count > 1 else { return (true, a.sizeThatFits(ProposedViewSize(width: width, height: nil)), .zero) }
        let b = subviews[1]
        let bw = min(box ?? b.sizeThatFits(.unspecified).width, width)
        let single = basis + gap + bw <= width + 0.5
        let aw = single ? width - gap - bw : width
        return (single, CGSize(width: aw, height: a.sizeThatFits(ProposedViewSize(width: aw, height: nil)).height),
                CGSize(width: bw, height: b.sizeThatFits(ProposedViewSize(width: bw, height: nil)).height))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let width = proposal.width.map { $0.isFinite ? $0 : 600 } ?? 600
        let p = plan(width, subviews)
        return CGSize(width: width, height: p.single ? max(p.a.height, p.b.height) : p.a.height + lineGap + p.b.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        guard !subviews.isEmpty else { return }
        let p = plan(bounds.width, subviews)
        let dy = { (h: CGFloat) in p.single && !top ? (bounds.height - h) / 2 : 0 }
        subviews[0].place(at: CGPoint(x: bounds.minX, y: bounds.minY + dy(p.a.height)), proposal: ProposedViewSize(p.a))
        guard subviews.count > 1 else { return }
        let at = p.single ? CGPoint(x: bounds.maxX - p.b.width, y: bounds.minY + dy(p.b.height))
            : CGPoint(x: bounds.minX, y: bounds.minY + p.a.height + lineGap)
        subviews[1].place(at: at, proposal: ProposedViewSize(p.b))
    }
}

/// `Section` (features/ui.jsx) with an optional mark before its title.
struct SettingsSection<Content: View, Actions: View>: View {
    let title: String
    var description: String?
    var mark: BrandMark.Kind?
    var danger = false
    var anchor: String?
    @ViewBuilder let content: Content
    @ViewBuilder let actions: Actions

    init(_ title: String, description: String? = nil, mark: BrandMark.Kind? = nil, danger: Bool = false, anchor: String? = nil,
         @ViewBuilder content: () -> Content, @ViewBuilder actions: () -> Actions) {
        self.title = title; self.description = description; self.mark = mark; self.danger = danger; self.anchor = anchor
        self.content = content(); self.actions = actions()
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if Actions.self == EmptyView.self { heading } else {
                WrapPair(basis: 260, top: true) { heading; FlowRow(spacing: 8) { actions } }
            }
            if Content.self != EmptyView.self { VStack(alignment: .leading, spacing: 0) { content }.frame(maxWidth: .infinity, alignment: .leading) }
        }
        .padding(24)
        .frame(maxWidth: .infinity, alignment: .leading)
        .tkCard(shadow: .xs, border: danger ? TK.borderDanger : TK.borderSubtle)
        .id(anchor ?? title)
    }

    private var heading: some View {
        HStack(alignment: .top, spacing: 12) {
            if let mark { BrandMark(mark) }
            VStack(alignment: .leading, spacing: 4) {
                Text(title).settingsLine(TKType.cardTitle.with(weight: .semibold)).foregroundStyle(danger ? TK.textDanger : TK.textPrimary)
                    .accessibilityAddTraits(.isHeader)
                    .padding(.top, mark == nil ? 0 : 4)
                if let description { Text(description).settingsLine(.bodySm).foregroundStyle(TK.textSecondary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }
}

extension SettingsSection where Actions == EmptyView {
    init(_ title: String, description: String? = nil, mark: BrandMark.Kind? = nil, danger: Bool = false, anchor: String? = nil,
         @ViewBuilder content: () -> Content) {
        self.init(title, description: description, mark: mark, danger: danger, anchor: anchor, content: content, actions: { EmptyView() })
    }
}

/// `SettingRow`: what a setting is on the left, its control in a 300 pt column on the right (under it on phones).
struct SettingControlRow<Control: View>: View {
    let label: String
    var help: String?
    var first = false
    @ViewBuilder let control: Control

    init(_ label: String, help: String? = nil, first: Bool = false, @ViewBuilder control: () -> Control) {
        self.label = label; self.help = help; self.first = first; self.control = control()
    }

    var body: some View {
        WrapPair(basis: 240, gap: 20, box: 300) {
            VStack(alignment: .leading, spacing: 3) {
                Text(label).settingsLine(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                if let help { Text(help).settingsLine(.meta).foregroundStyle(TK.textTertiary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) { control }.frame(maxWidth: .infinity, alignment: .trailing)
        }
        .padding(.vertical, 16)
        .overlay(alignment: .top) { if !first { SettingsLine() } }
    }
}

/// `Row`: a title and details with controls beside them (under them on phones).
struct SettingsListRow<Controls: View>: View {
    let title: String
    var meta: String?
    var first = false
    @ViewBuilder let controls: Controls

    init(_ title: String, meta: String? = nil, first: Bool = false, @ViewBuilder controls: () -> Controls) {
        self.title = title; self.meta = meta; self.first = first; self.controls = controls()
    }

    var body: some View {
        WrapPair(basis: 220) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title).settingsLine(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                if let meta { Text(meta).settingsLine(.meta).foregroundStyle(TK.textTertiary) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            FlowRow(spacing: 8) { controls }
        }
        .padding(.vertical, 12)
        .overlay(alignment: .top) { if !first { SettingsLine() } }
        .contentShape(.rect)
    }
}

extension View {
    /// `tkFont` with the web's whole line box: CSS spreads the line height above and below the text,
    /// SwiftUI only puts it between lines.
    func settingsLine(_ type: TKType) -> some View {
        let natural = UIFont(name: type.weight.postScript, size: type.size)?.lineHeight ?? type.size * 1.2
        return tkFont(type).padding(.vertical, (type.size * type.lineHeight - natural) / 2)
    }
}

struct SettingsLine: View {
    var body: some View { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
}

/// `Meta`: quiet details.
struct SettingsMeta: View {
    let text: String
    var color: Color = TK.textTertiary
    init(_ text: String, color: Color = TK.textTertiary) { self.text = text; self.color = color }
    var body: some View { Text(text).settingsLine(.meta).foregroundStyle(color).fixedSize(horizontal: false, vertical: true) }
}

struct SettingsEyebrow: View {
    let text: String
    init(_ text: String) { self.text = text }
    var body: some View {
        Text(text.uppercased()).tkFont(.eyebrow).foregroundStyle(TK.textTertiary).padding(.top, 4).padding(.bottom, 8)
            .accessibilityLabel(Text(text)).accessibilityAddTraits(.isHeader)
    }
}

/// `Loading`: a small spinner with words.
struct SettingsLoading: View {
    var label = "Loading"
    var body: some View {
        HStack(spacing: 8) { ProgressView().controlSize(.small); Text(label + "…") }
            .tkFont(.bodySm).foregroundStyle(TK.textTertiary).padding(.vertical, 8).accessibilityElement(children: .combine)
    }
}

/// `SectionBoundary`: one section that couldn't load, with why and a way to try again.
struct SettingsLoadError: View {
    let title: String
    var reason: String?
    let retry: () -> Void

    var body: some View {
        WrapPair(basis: 200) {
            VStack(alignment: .leading, spacing: 2) {
                Text(title + " couldn’t load.").tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                if let reason { SettingsMeta(reason) }
            }
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
            TKButton("Try again", size: .sm, action: retry)
        }
        .padding(.horizontal, 16).padding(.vertical, 12)
        .background(TK.surfaceWarningSubtle, in: .rect(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
    }
}

extension View {
    /// Loads a server value for as long as the view is on screen, again after `retry()`.
    func loads(_ value: ServerValue, _ engine: Engine, _ name: String, _ args: [String: JSONValue]?) -> some View {
        task(id: ServerValueKey(args: args, attempt: value.attempt)) { if let args { await value.run(engine, name, args) } }
    }
}

private struct ServerValueKey: Hashable { let args: [String: JSONValue]?; let attempt: Int }

/// A number with its label on a quiet tile (Members and Data & Trash).
struct SettingsStats: View {
    let items: [(value: Int, label: String)]
    var minimum: CGFloat = 140

    var body: some View {
        LazyVGrid(columns: [GridItem(.adaptive(minimum: minimum), spacing: 12)], spacing: 12) {
            ForEach(items, id: \.label) { it in
                VStack(alignment: .leading, spacing: 4) {
                    Text(it.value.formatted()).settingsLine(TKType.metricSm.with(tracking: -0.055)).foregroundStyle(TK.textPrimary)
                    Text(it.label).settingsLine(.labelSm).foregroundStyle(TK.textSecondary)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .padding(.horizontal, 16).padding(.vertical, 12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(TK.surfaceSubtle, in: .rect(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(TK.borderSubtle, lineWidth: 1))
                .accessibilityElement(children: .combine)
            }
        }
    }
}

/// `Steps`: numbered instructions. `**bold**` works.
struct SettingsSteps: View {
    let items: [String]
    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(items.enumerated()), id: \.offset) { i, text in
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text("\(i + 1).").frame(minWidth: 16, alignment: .trailing)
                    Text(LocalizedStringKey(text)).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
        .tkFont(.bodySm).foregroundStyle(TK.textSecondary)
    }
}

/// `CodeBlock`: a command or a snippet with Copy.
struct SettingsCode: View {
    var label: String?
    let code: String
    @Environment(Toasts.self) private var toasts

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            if let label { Text(label).tkFont(.label).foregroundStyle(TK.textSecondary) }
            Text(code).font(.system(.footnote, design: .monospaced)).foregroundStyle(TK.textPrimary).textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
                .padding(12).padding(.trailing, 64).frame(maxWidth: .infinity, minHeight: 40, alignment: .leading)
                .background(TK.surfaceSunken, in: .rect(cornerRadius: 4))
                .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TK.borderSubtle, lineWidth: 1))
                .overlay(alignment: .topTrailing) { TKButton("Copy", icon: "copy", size: .sm) { toasts.copy(code) }.padding(6) }
        }
    }
}

extension Toasts {
    func copy(_ text: String, _ said: String = "Copied") {
        UIPasteboard.general.string = text
        push(Toast(tone: said == "Copied" ? .info : .success, title: said))
    }

    /// `run`: a server call with a toast when it worked and the server's words when it didn't.
    @discardableResult
    func run(ok: String? = nil, fail: String, _ work: () async throws -> JSONValue) async -> JSONValue? {
        do {
            let r = try await work()
            if let ok { push(Toast(tone: .success, title: ok)) }
            return r
        } catch NativeAuth.Failure.cancelled {
            return nil
        } catch {
            push(Toast(tone: .error, title: fail, description: Engine.errorText(error)))
            return nil
        }
    }
}

/// "just now", "5 min ago", "3 h ago", "Dec 24" (`relDate`).
func settingsRelDate(_ at: Double?, now: Double = Clock.nowMs) -> String {
    guard let at, at > 0 else { return "never" }
    let d = now - at
    if d < 60e3 { return "just now" }
    if d < 3600e3 { return "\(Int((d / 60e3).rounded())) min ago" }
    if d < 86400e3 { return "\(Int((d / 3600e3).rounded())) h ago" }
    let date = Date(timeIntervalSince1970: at / 1000)
    let sameYear = Calendar.current.isDate(date, equalTo: Date(timeIntervalSince1970: now / 1000), toGranularity: .year)
    return date.formatted(sameYear ? .dateTime.month(.abbreviated).day() : .dateTime.month(.abbreviated).day().year())
}

extension Date {
    /// "Thu, Dec 24, 12:45 AM", as the web writes a moment (the system's own style says "at").
    func settingsMoment(weekday: Bool = false) -> String {
        var day: Date.FormatStyle = .dateTime.month(.abbreviated).day()
        if weekday { day = day.weekday(.abbreviated) } else if !Calendar.current.isDate(self, equalTo: Date(), toGranularity: .year) { day = day.year() }
        return formatted(day) + ", " + formatted(date: .omitted, time: .shortened)
    }
}

extension View {
    /// Nothing in release builds.
    func sampleTheme(_ engine: Engine) -> some View {
        #if DEBUG
        onAppear { SettingsSamples.applyTheme(engine) }
        #else
        self
        #endif
    }
}

// MARK: fields

/// `DS.Select size="sm"`: 32 tall, 13 pt, the system menu to choose.
struct SettingsSelect: View {
    let label: String
    let options: [(value: String, label: String)]
    let value: String?
    var placeholder = "Select"
    let pick: (String) -> Void

    var body: some View {
        Menu {
            Picker(label, selection: Binding(get: { value ?? "" }, set: { v in if v != value { pick(v) } })) {
                ForEach(options, id: \.value) { Text($0.label).tag($0.value) }
            }
        } label: { SettingsSelectShell(text: options.first { $0.value == value }?.label, placeholder: placeholder) }
        .tkHitSlop()
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(options.first { $0.value == value }?.label ?? placeholder))
    }
}

struct SettingsSelectShell: View {
    let text: String?
    var placeholder = "Select"
    var hugs = false
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        HStack(spacing: 8) {
            Text(text ?? placeholder).tkFont(.bodySm).lineLimit(1)
                .foregroundStyle(!isEnabled ? TK.textDisabled : text == nil ? TK.textPlaceholder : TK.textPrimary)
            if !hugs { Spacer(minLength: 0) }
            TKIcon("chevron-down", size: 15).foregroundStyle(TK.textTertiary)
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 32)
        .background(isEnabled ? TK.surfaceDefault : TK.surfaceMuted, in: .rect(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, lineWidth: 1))
        .tkShadow(.xs)
        .contentShape(.rect)
    }
}

/// `AutoText`: a text field that saves when you leave it or press Return.
struct SettingsAutoText: View {
    let label: String
    let value: String
    var placeholder = ""
    /// False puts the old value back.
    let save: (String) -> Bool
    @State private var draft = ""
    @State private var loaded = false
    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var isEnabled

    var body: some View {
        TextField(label, text: $draft, prompt: Text(placeholder).foregroundStyle(TK.textPlaceholder))
            .tkFont(.control(16, .regular))
            .foregroundStyle(isEnabled ? TK.textPrimary : TK.textDisabled)
            .focused($focused)
            .submitLabel(.done)
            .modifier(TKFieldBox(focused: focused, disabled: !isEnabled, radius: 5, padX: 12))
            .onTapGesture { focused = true }
            .onAppear { if !loaded { draft = value; loaded = true } }
            .onChange(of: value) { _, now in if !focused { draft = now } }
            .onChange(of: focused) { _, on in if !on { commit() } }
            // Going back with the keyboard up saves too.
            .onDisappear { if focused { commit() } }
            .accessibilityLabel(Text(label))
    }

    private func commit() {
        guard loaded, draft != value else { return }
        if !save(draft) { draft = value }
    }
}

/// "Saved", for a moment after a change (`useSaved`).
struct SettingsSavedTick: View {
    @Binding var at: Date?

    var body: some View {
        Group {
            if at != nil {
                HStack(spacing: 4) { TKIcon("check", size: 13); Text("Saved") }.tkFont(.meta).foregroundStyle(TK.textSuccess)
                    .transition(.opacity)
            } else { Color.clear.frame(width: 0, height: 0) }
        }
        .animation(TKMotion.fast, value: at)
        .task(id: at) {
            guard at != nil else { return }
            AccessibilityNotification.Announcement("Saved").post()
            try? await Task.sleep(for: .seconds(1.8))
            if !Task.isCancelled { at = nil }
        }
    }
}

/// A searchable choice (time zones): the field, and a panel with a search box and each zone's offset.
struct TimeZoneSelect: View {
    let value: String?
    let pick: (String) -> Void
    @State private var open = false

    var body: some View {
        Button { open = true } label: { SettingsSelectShell(text: value.map(TimeZones.label)) }
            .buttonStyle(.plain).tkHitSlop()
            .accessibilityLabel(Text("Time zone"))
            .accessibilityValue(Text(value.map(TimeZones.label) ?? "Select"))
            .popover(isPresented: $open) {
                TimeZoneList(value: value) { open = false; pick($0) }
                    .frame(width: 300, height: 340)
                    .presentationBackground(TK.surfaceDefault)
                    .presentationCompactAdaptation(.popover)
            }
    }
}

private struct TimeZoneList: View {
    let value: String?
    let pick: (String) -> Void
    @State private var query = ""
    @State private var zones: [TimeZones.Option] = []

    var body: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        let shown = q.isEmpty ? zones : zones.filter { $0.matches(q) }
        VStack(spacing: 0) {
            TKSearchField(placeholder: "Search time zones", text: $query).padding(.horizontal, 12).padding(.top, 14).padding(.bottom, 8)
                .overlay(alignment: .bottom) { SettingsLine() }
            ScrollViewReader { proxy in
                ScrollView {
                    LazyVStack(spacing: 1) {
                        ForEach(shown) { z in row(z).id(z.id) }
                        if shown.isEmpty && !zones.isEmpty {
                            Text("No matches for “\(q)”").tkFont(.bodySm).foregroundStyle(TK.textTertiary)
                                .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }
                    .padding(4)
                }
                .onAppear {
                    zones = TimeZones.options(including: value)
                    if let value { Task { proxy.scrollTo(value, anchor: .center) } }
                }
            }
        }
    }

    private func row(_ z: TimeZones.Option) -> some View {
        Button { pick(z.id) } label: {
            HStack(spacing: 12) {
                Text(z.label).tkFont(.bodySm).foregroundStyle(TK.textPrimary).multilineTextAlignment(.leading)
                Spacer(minLength: 0)
                Text(z.hint).tkFont(.meta).foregroundStyle(TK.textTertiary)
                TKIcon("check", size: 15, strokeWidth: 2).foregroundStyle(TK.accent).opacity(z.id == value ? 1 : 0)
            }
            .padding(.horizontal, 10).frame(minHeight: 44)
            .background(z.id == value ? TK.surfaceSubtle : .clear, in: .rect(cornerRadius: 4))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(z.id == value ? .isSelected : [])
    }
}

/// src/shared/timezones.ts: every zone, west to east, with its offset now.
enum TimeZones {
    struct Option: Identifiable {
        let id: String, label: String, hint: String, offset: Int
        func matches(_ q: String) -> Bool {
            (label + " " + id.replacingOccurrences(of: "_", with: " ") + " " + hint).localizedCaseInsensitiveContains(q)
        }
    }

    static func label(_ zone: String) -> String { zone.replacingOccurrences(of: "_", with: " ") }

    /// "GMT+5:30", "GMT-8", "GMT+0".
    static func offsetText(_ minutes: Int) -> String {
        let a = abs(minutes)
        return "GMT" + (minutes < 0 ? "-" : "+") + "\(a / 60)" + (a % 60 == 0 ? "" : ":" + T.pad(a % 60))
    }

    static func options(including extra: String? = nil, at date: Date = Date()) -> [Option] {
        var names = Set(TimeZone.knownTimeZoneIdentifiers.filter { $0 != "GMT" })
        names.insert("UTC")
        if let extra, !extra.isEmpty { names.insert(extra) }
        return names.map { n in
            let m = (TimeZone(identifier: n)?.secondsFromGMT(for: date) ?? 0) / 60
            return Option(id: n, label: label(n), hint: offsetText(m), offset: m)
        }
        .sorted { $0.offset != $1.offset ? $0.offset < $1.offset : $0.label < $1.label }
    }
}

// MARK: dialogs

/// A yes/no question whose answer may take a moment: the dialog stays, busy, until it's done
/// (`ConfirmDialog`). `run` returns what went wrong, or nil.
struct SettingsAsk: Identifiable {
    let id = UUID()
    var title: String
    var message: String
    var action: String
    var danger = true
    var run: @MainActor () async -> String?
}

extension View {
    func settingsAsk(_ item: Binding<SettingsAsk?>) -> some View {
        sheet(item: item) { SettingsAskDialog(ask: $0) }
    }

    /// Hands a file to the system share sheet (Save to Files, AirDrop, Mail…).
    func sharesFile(_ file: Binding<SharedFile?>) -> some View {
        onChange(of: file.wrappedValue?.id) { _, id in
            guard id != nil, let url = file.wrappedValue?.url else { return }
            file.wrappedValue = nil
            ShareSheet.present(url)
        }
    }
}

private struct SettingsAskDialog: View {
    let ask: SettingsAsk
    @State private var busy = false
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TKDialog(ask.title, description: ask.message, danger: ask.danger) {
            if let error { TKErrorState(title: error) }
        } footer: {
            TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }.disabled(busy)
            TKButton(ask.action, variant: ask.danger ? .destructive : .primary, fullWidth: true, loading: busy) {
                busy = true
                error = nil
                Task {
                    error = await ask.run()
                    busy = false
                    if error == nil { dismiss() }
                }
            }
        }
        .interactiveDismissDisabled(busy)
    }
}

struct SharedFile: Identifiable {
    let id = UUID()
    let url: URL

    /// Writes the file where the share sheet can read it. The name loses what a file name can't hold.
    static func write(_ name: String, _ data: Data) throws -> SharedFile {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("Exports/" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let url = dir.appendingPathComponent(name.replacing(/[\\\/:*?"<>|]+/, with: "-"))
        try data.write(to: url, options: .atomic)
        return SharedFile(url: url)
    }

    static func write(_ name: String, json: JSONValue) throws -> SharedFile {
        let e = JSONEncoder()
        e.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
        return try write(name, e.encode(json))
    }
}

/// The system share sheet over whatever is on screen, dialogs included. (Inside a SwiftUI sheet it
/// takes the dialog under it down when it closes.)
@MainActor
enum ShareSheet {
    static func present(_ url: URL) {
        let windows = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }.flatMap(\.windows)
        guard var top = (windows.first(where: \.isKeyWindow) ?? windows.first)?.rootViewController else { return }
        while let next = top.presentedViewController, !next.isBeingDismissed { top = next }
        let sheet = UIActivityViewController(activityItems: [url], applicationActivities: nil)
        // On iPad it's a popover and needs a place to point at.
        sheet.popoverPresentationController?.sourceView = top.view
        sheet.popoverPresentationController?.sourceRect = CGRect(x: top.view.bounds.midX, y: top.view.bounds.midY, width: 0, height: 0)
        sheet.popoverPresentationController?.permittedArrowDirections = []
        top.present(sheet, animated: true)
    }
}
