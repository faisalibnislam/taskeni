import SwiftUI

/// `DS.FieldMessage`: a hint, or an error / success / warning with its icon.
struct TKFieldMessage: View {
    enum Tone { case hint, error, success, warning }
    let text: String
    var tone: Tone = .hint

    init(_ text: String, tone: Tone = .hint) { self.text = text; self.tone = tone }

    var body: some View {
        let (color, icon): (Color, String?) = switch tone {
        case .hint: (TK.textTertiary, nil)
        case .error: (TK.textDanger, "circle-alert")
        case .success: (TK.textSuccess, "circle-check")
        case .warning: (TK.textWarning, "triangle-alert")
        }
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if let icon { TKIcon(icon, size: 13).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 } }
            Text(text).fixedSize(horizontal: false, vertical: true)
        }
        .tkFont(.meta).foregroundStyle(color).padding(.top, 8)
        .accessibilityElement(children: .combine)
    }
}

/// `DS.Textarea`: 12 padding, radius 6, at least `rows` lines, growing with the text.
struct TKTextArea: View {
    var label: String?
    let placeholder: String
    @Binding var text: String
    var rows = 4
    var maxRows = 14
    var maxLength: Int?
    var hint: String?
    var error: String?
    @FocusState private var focused: Bool

    init(_ label: String? = nil, placeholder: String, text: Binding<String>, rows: Int = 4, maxRows: Int = 14, maxLength: Int? = nil,
         hint: String? = nil, error: String? = nil) {
        self.label = label; self.placeholder = placeholder; _text = text; self.rows = rows; self.maxRows = max(rows, maxRows)
        self.maxLength = maxLength; self.hint = hint; self.error = error
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let label { Text(label).tkFont(.label).foregroundStyle(TK.textSecondary).padding(.bottom, 8) }
            TextField(label ?? placeholder, text: $text, prompt: Text(placeholder).foregroundStyle(TK.textPlaceholder), axis: .vertical)
                .tkFont(TKType.body.with(size: 16))
                .foregroundStyle(TK.textPrimary)
                .focused($focused)
                .lineLimit(rows...maxRows)
                .padding(.vertical, 12)
                .modifier(TKFieldBox(focused: focused, invalid: error != nil, radius: 6, padX: 12))
                .onTapGesture { focused = true }
                .onChange(of: text) { _, now in if let maxLength, now.count > maxLength { text = String(now.prefix(maxLength)) } }
            HStack(alignment: .top) {
                if let error { TKFieldMessage(error, tone: .error) } else if let hint { TKFieldMessage(hint) }
                Spacer(minLength: 0)
                if let maxLength { TKFieldMessage("\(text.count)/\(maxLength)") }
            }
        }
    }
}

/// `DS.DatePicker` (src/ds/forms/DatePicker.jsx): Today / Tomorrow / Next week, a Monday-first month,
/// an optional time column, and a footer saying what's chosen with Clear. Put it in `tkPopover`
/// (width 300, or 440 with times) or a sheet. Dates are "YYYY-MM-DD", times "HH:mm".
struct TKDatePicker: View {
    let value: String?
    var shortcuts = true
    var emptyLabel = "No date"
    let onSelect: (String) -> Void
    var onClear: (() -> Void)?
    var time: String?
    var onTime: ((String?) -> Void)?
    @State private var month: String

    init(value: String?, shortcuts: Bool = true, emptyLabel: String = "No date", time: String? = nil,
         onTime: ((String?) -> Void)? = nil, onClear: (() -> Void)? = nil, onSelect: @escaping (String) -> Void) {
        self.value = value; self.shortcuts = shortcuts; self.emptyLabel = emptyLabel; self.time = time
        self.onTime = onTime; self.onClear = onClear; self.onSelect = onSelect
        _month = State(initialValue: String((value ?? T.todayISO()).prefix(8)) + "01")
    }

    private var today: String { T.todayISO() }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if shortcuts { quick }
            HStack(alignment: .top, spacing: 12) {
                calendar.frame(minWidth: onTime == nil ? 252 : 228)
                if onTime != nil { times }
            }
            HStack(spacing: 8) {
                TKIcon("calendar", size: 14).foregroundStyle(TK.textTertiary)
                Text(summary).tkFont(.bodySm).foregroundStyle(value == nil ? TK.textTertiary : TK.textPrimary).lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let onClear { TKButton("Clear", variant: .subtle, size: .sm, action: onClear).disabled(value == nil) }
            }
            .padding(.top, 12)
            .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
        }
    }

    private var summary: String {
        guard let value else { return emptyLabel }
        return T.fmtWeekdayLong(value) + ", " + value.prefix(4) + (time.map { " · " + T.fmtTime($0) } ?? "")
    }

    private var quick: some View {
        HStack(spacing: 8) {
            let nextMonday = T.addDays(today, { let d = (8 - T.weekday(today)) % 7; return d == 0 ? 7 : d }())
            ForEach([("Today", today), ("Tomorrow", T.addDays(today, 1)), ("Next week", nextMonday)], id: \.0) { label, iso in
                Button { pick(iso) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(label).tkFont(.control(12)).foregroundStyle(TK.textPrimary)
                        Text(T.dow[T.weekday(iso)] + " " + T.fmtShort(iso)).tkFont(.meta).foregroundStyle(TK.textTertiary)
                    }
                    .lineLimit(1).minimumScaleFactor(0.8)
                    .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                    .background(TK.surfaceDefault, in: .rect(cornerRadius: 4))
                    .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(value == iso ? TK.textPrimary : TK.borderSubtle, lineWidth: 1))
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(value == iso ? .isSelected : [])
            }
        }
    }

    private var calendar: some View {
        VStack(spacing: 12) {
            HStack(spacing: 2) {
                let p = month.split(separator: "-").compactMap { Int($0) }
                Text("\(T.monLong[p[1] - 1]) \(String(p[0]))").tkFont(.control(13)).foregroundStyle(TK.textPrimary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                TKIconButton("chevron-left", label: "Previous month", size: .sm) { step(-1) }
                TKIconButton("chevron-right", label: "Next month", size: .sm) { step(1) }
            }
            .padding(.horizontal, 2)
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
                ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { _, d in
                    Text(d).tkFont(.labelSm).foregroundStyle(TK.textTertiary).padding(.bottom, 6).accessibilityHidden(true)
                }
                ForEach(days, id: \.self) { iso in day(iso) }
            }
        }
    }

    private func day(_ iso: String) -> some View {
        let on = iso == value, isToday = iso == today, outside = iso.prefix(7) != month.prefix(7)
        return Button { pick(iso) } label: {
            Text(String(Int(iso.suffix(2)) ?? 0))
                .tkFont(.control(13, on || isToday ? .semibold : .regular)).monospacedDigit()
                .foregroundStyle(on ? TK.surfaceDefault : outside ? TK.textTertiary : TK.textPrimary)
                .opacity(outside && !on ? 0.7 : 1)
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(on ? TK.textPrimary : .clear, in: .rect(cornerRadius: 4))
                .overlay { if isToday && !on { RoundedRectangle(cornerRadius: 4).strokeBorder(TK.textPrimary, lineWidth: 1.5) } }
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(T.fmtWeekdayLong(iso) + (isToday ? ", today" : "")))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private var times: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) { TKIcon("clock", size: 13); Text("Time") }.tkFont(.labelSm).foregroundStyle(TK.textTertiary).padding(.leading, 4)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(spacing: 1) {
                        timeRow("No time", nil)
                        ForEach(Self.slots, id: \.self) { timeRow(T.fmtTime($0), $0).id($0) }
                    }
                }
                .frame(height: 264)
                .onAppear { proxy.scrollTo(time ?? "09:00", anchor: .top) }
            }
        }
        .frame(width: 112)
        .padding(.leading, 12)
        .overlay(alignment: .leading) { Rectangle().fill(TK.borderSubtle).frame(width: 1) }
    }

    private func timeRow(_ label: String, _ t: String?) -> some View {
        let on = t == time
        return Button { onTime?(t) } label: {
            Text(label).tkFont(.control(13, on && t != nil ? .medium : .regular)).monospacedDigit()
                .foregroundStyle(t == nil ? TK.textSecondary : on ? TK.surfaceDefault : TK.textPrimary)
                .padding(8).frame(maxWidth: .infinity, alignment: .leading)
                .background(on ? (t == nil ? TK.surfaceMuted : TK.textPrimary) : .clear, in: .rect(cornerRadius: 4))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    static let slots: [String] = stride(from: 7 * 60, through: 21 * 60, by: 30).map { T.pad($0 / 60) + ":" + T.pad($0 % 60) }

    private var days: [String] {
        let start = T.addDays(month, -((T.weekday(month) + 6) % 7))
        return (0..<42).map { T.addDays(start, $0) }
    }

    private func pick(_ iso: String) { month = iso.prefix(8) + "01"; onSelect(iso) }

    private func step(_ n: Int) {
        var y = Int(month.prefix(4)) ?? 2026, m = (Int(month.dropFirst(5).prefix(2)) ?? 1) + n
        if m < 1 { m = 12; y -= 1 } else if m > 12 { m = 1; y += 1 }
        month = "\(y)-\(T.pad(m))-01"
    }
}

/// `DS.MemberPicker`'s panel: a search field and the people, with check marks. Put it in `tkPopover`
/// (width 244, padding 0). `selected` changes as people are tapped.
struct TKMemberList: View {
    let people: [Doc]
    @Binding var selected: [String]
    var multiple = true
    var onPick: (() -> Void)?
    @State private var query = ""

    var body: some View {
        let q = query.trimmingCharacters(in: .whitespaces)
        let shown = people.filter { q.isEmpty || $0.string("name").localizedCaseInsensitiveContains(q) }
        VStack(spacing: 0) {
            HStack(spacing: 8) {
                TKIcon("search", size: 14).foregroundStyle(TK.textTertiary)
                TextField("Find a teammate", text: $query, prompt: Text("Find a teammate").foregroundStyle(TK.textPlaceholder))
                    .tkFont(.control(16, .regular)).autocorrectionDisabled()
            }
            .padding(.horizontal, 12).frame(minHeight: 44)
            .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
            VStack(spacing: 0) {
                ForEach(shown, id: \.id) { u in
                    let on = selected.contains(u.id)
                    Button {
                        if !multiple { selected = [u.id]; onPick?() } else if on { selected.removeAll { $0 == u.id } } else { selected.append(u.id) }
                    } label: {
                        HStack(spacing: 8) {
                            TKAvatar(name: u.string("name"), src: u.str("avatar"), color: u.str("color"), size: .sm).accessibilityHidden(true)
                            VStack(alignment: .leading, spacing: 0) {
                                Text(u.string("name")).tkFont(.bodySm).foregroundStyle(TK.textPrimary)
                                if let t = u.str("title"), !t.isEmpty { Text(t).tkFont(.meta).foregroundStyle(TK.textTertiary) }
                            }
                            .lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            if on { TKIcon("check", size: 15, strokeWidth: 2).foregroundStyle(TK.accent) }
                        }
                        .padding(8).frame(minHeight: 44).contentShape(.rect)
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
                if shown.isEmpty { Text("No teammates found").tkFont(.meta).foregroundStyle(TK.textTertiary).padding(20) }
            }
            .padding(4)
        }
    }
}
