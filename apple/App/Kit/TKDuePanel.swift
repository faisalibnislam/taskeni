import SwiftUI

/// DS.DatePicker as one panel (src/ds/forms/DatePicker.jsx): quick picks with their dates, the month
/// under one header (arrows on the right), six weeks of days (Monday first, the neighbouring months'
/// days too), and, when `onTime` is given, a time column beside it starting with "No time". The
/// footer says what's chosen and clears it. Dates are "YYYY-MM-DD", times "HH:mm" (24h).
struct DueTimePanel: View {
    let today: String
    var value: String?
    var time: String? = nil
    var shortcuts = true
    var emptyLabel = "No date"
    let onSelect: (String) -> Void
    var onTime: ((String?) -> Void)? = nil
    var onClear: (() -> Void)? = nil
    @State private var month: (y: Int, m: Int) = (2026, 1)

    private static let months = ["January", "February", "March", "April", "May", "June", "July", "August", "September", "October", "November", "December"]
    private static let dow = ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 10) {
                    if shortcuts { quickPicks }
                    HStack(spacing: 2) {
                        Text("\(Self.months[month.m - 1]) \(String(month.y))")
                            .font(TK.Font.of(14, .medium, .subheadline)).foregroundStyle(TK.ink)
                            .frame(maxWidth: .infinity, alignment: .leading)
                        TKIconButton(icon: "chevron-left", label: "Previous month", variant: .subtle, size: .sm) { step(-1) }
                        TKIconButton(icon: "chevron-right", label: "Next month", variant: .subtle, size: .sm) { step(1) }
                    }
                    .padding(.horizontal, 2)
                    grid
                }
                .frame(maxWidth: .infinity)
                if onTime != nil { timeColumn }
            }
            HStack(spacing: 8) {
                TKIcon("calendar", size: 14).foregroundStyle(TK.ink3)
                Text(summary)
                    .font(TK.Font.bodySm)
                    .foregroundStyle(value == nil ? TK.ink3 : TK.ink)
                    .lineLimit(1)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let onClear {
                    TKButton("Clear", variant: .subtle, size: .sm) { Haptics.tap(); onClear() }.disabled(value == nil)
                }
            }
            .padding(.top, 10)
            .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
        }
        .padding(16)
        .onAppear { show(value ?? today) }
    }

    private var summary: String {
        guard let v = value, let p = Self.parts(v) else { return emptyLabel }
        var s = "\(Self.dow[Self.weekday(v)]), \(Self.months[p.m - 1].prefix(3)) \(p.d), \(p.y)"
        if onTime != nil, let t = time { s += " · " + Self.label(t) }
        return s
    }

    private var quickPicks: some View {
        let wd = Self.weekday(today)
        let quick = [("Today", today), ("Tomorrow", DueText.add(1, to: today)), ("Next week", DueText.add((8 - wd) % 7 == 0 ? 7 : (8 - wd) % 7, to: today))]
        return HStack(spacing: 6) {
            ForEach(quick, id: \.0) { q in
                let on = value == q.1
                Button { pick(q.1) } label: {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(q.0).font(TK.Font.of(12, .medium, .caption)).foregroundStyle(TK.ink).lineLimit(1).minimumScaleFactor(0.8)
                        // The weekday too where there's room (iPad); the date alone on a phone.
                        ViewThatFits(in: .horizontal) {
                            Text("\(Self.dow[Self.weekday(q.1)]) \(Self.short(q.1))")
                            Text(Self.short(q.1))
                        }
                        .font(TK.Font.meta).foregroundStyle(TK.ink3).lineLimit(1)
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 7)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: TK.R.md, style: .continuous).strokeBorder(on ? TK.ink : TK.borderSubtle))
                    .contentShape(Rectangle())
                }
                .buttonStyle(TKPressStyle())
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private var grid: some View {
        let cells = Self.cells(month.y, month.m)
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 2) {
            ForEach(Array(["M", "T", "W", "T", "F", "S", "S"].enumerated()), id: \.offset) { _, w in
                Text(w).font(TK.Font.labelSm).foregroundStyle(TK.ink3).padding(.bottom, 6).accessibilityHidden(true)
            }
            ForEach(cells, id: \.iso) { c in
                let on = value == c.iso
                let isToday = today == c.iso
                Button { pick(c.iso) } label: {
                    Text("\(c.d)")
                        .font(TK.Font.of(14, on || isToday ? .semibold : .regular, .subheadline).monospacedDigit())
                        .foregroundStyle(on ? TK.surface : c.outside ? TK.ink3 : TK.ink)
                        .opacity(c.outside && !on ? 0.7 : 1)
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(on ? TK.ink : .clear, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                        .overlay { if isToday && !on { RoundedRectangle(cornerRadius: TK.R.md, style: .continuous).strokeBorder(TK.ink, lineWidth: 1.5) } }
                        .contentShape(Rectangle())
                }
                .buttonStyle(TKRowPressStyle(radius: TK.R.md))
                .accessibilityLabel(c.iso + (isToday ? ", today" : ""))
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }

    private var timeColumn: some View {
        let times = stride(from: 7 * 60, through: 21 * 60, by: 30).map { String(format: "%02d:%02d", $0 / 60, $0 % 60) }
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 6) { TKIcon("clock", size: 13); Text("Time") }
                .font(TK.Font.labelSm).foregroundStyle(TK.ink3)
                .padding(.horizontal, 4).padding(.top, 2).padding(.bottom, 8)
            ScrollViewReader { proxy in
                ScrollView {
                    VStack(alignment: .leading, spacing: 1) {
                        timeRow(nil, label: "No time").id("none")
                        ForEach(times, id: \.self) { t in timeRow(t, label: Self.label(t)).id(t) }
                    }
                }
                .scrollIndicators(.hidden)
                .onAppear { proxy.scrollTo(time ?? "09:00", anchor: .top) }
            }
            // As tall as the calendar beside it.
            .frame(height: shortcuts ? 330 : 282)
        }
        .frame(width: 96)
        .padding(.leading, 12)
        .overlay(alignment: .leading) { Rectangle().fill(TK.borderSubtle).frame(width: 1) }
    }

    private func timeRow(_ t: String?, label: String) -> some View {
        let on = t == time
        return Button {
            Haptics.select()
            onTime?(t)
        } label: {
            Text(label)
                .font(t == nil ? TK.Font.bodySm : TK.Font.of(14, on ? .medium : .regular, .subheadline).monospacedDigit())
                .foregroundStyle(on && t != nil ? TK.surface : t == nil ? TK.ink2 : TK.ink)
                .lineLimit(1)
                .padding(.horizontal, 8)
                .frame(maxWidth: .infinity, minHeight: 32, alignment: .leading)
                .background(on ? (t == nil ? TK.muted : TK.ink) : .clear, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(TKRowPressStyle(radius: TK.R.md))
        .accessibilityAddTraits(on ? .isSelected : [])
    }

    private func pick(_ iso: String) {
        Haptics.select()
        show(iso)
        onSelect(iso)
    }

    private func show(_ iso: String) {
        if let p = Self.parts(iso) { month = (p.y, p.m) }
    }

    private func step(_ n: Int) {
        var m = month.m + n, y = month.y
        if m < 1 { m = 12; y -= 1 }
        if m > 12 { m = 1; y += 1 }
        month = (y, m)
    }

    // MARK: dates (calendar days, no time zone)

    static func parts(_ iso: String) -> (y: Int, m: Int, d: Int)? {
        let p = iso.split(separator: "-").compactMap { Int($0) }
        return p.count == 3 ? (p[0], p[1], p[2]) : nil
    }

    private static var utc: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = TimeZone(identifier: "UTC")!
        return c
    }

    static func weekday(_ iso: String) -> Int {
        guard let d = DueText.date(iso) else { return 0 }
        return utc.component(.weekday, from: d) - 1
    }

    static func short(_ iso: String) -> String {
        guard let p = parts(iso) else { return iso }
        return "\(months[p.m - 1].prefix(3)) \(p.d)"
    }

    /// "14:30" → "2:30 PM", as the web's time labels.
    static func label(_ t: String) -> String {
        let p = t.split(separator: ":").compactMap { Int($0) }
        guard p.count >= 2 else { return t }
        let h = p[0] % 12 == 0 ? 12 : p[0] % 12
        return "\(h):" + String(format: "%02d", p[1]) + (p[0] < 12 ? " AM" : " PM")
    }

    private static func cells(_ y: Int, _ m: Int) -> [(iso: String, d: Int, outside: Bool)] {
        let cal = utc
        guard let first = cal.date(from: DateComponents(year: y, month: m, day: 1)) else { return [] }
        let startCol = (cal.component(.weekday, from: first) + 5) % 7
        return (0..<42).map { i in
            let d = cal.date(byAdding: .day, value: i - startCol, to: first)!
            let c = cal.dateComponents([.year, .month, .day], from: d)
            return (String(format: "%04d-%02d-%02d", c.year!, c.month!, c.day!), c.day!, c.month! != m)
        }
    }
}
