import SwiftUI

/// Home (generated/ScrHome.jsx with controller.jsx `chartsVM` and the `due` values): At a glance
/// with the gauge, Your tasks (a deck of cards or a list), the Inbox preview, then My home's cards.
struct HomeScreen: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(\.pageWidth) private var width
    @State private var dueTab = "all"
    @State private var dueView = "focus"
    @State private var dueIdx = 0

    var body: some View {
        let data = HomeData(engine.state)
        Page {
            VStack(alignment: .leading, spacing: 16) {
                FlowRow(spacing: 16) {
                    glance(data).frame(width: width < 700 ? max(0, width - 2 * TKSpace.pagePadX(width: width)) : nil)
                    yourTasks(data).frame(width: width < 700 ? max(0, width - 2 * TKSpace.pagePadX(width: width)) : nil)
                }
                HomeInboxCard()
                MyHomeCards()
            }
        }
    }

    // MARK: At a glance

    private func glance(_ d: HomeData) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                Text("AT A GLANCE").tkFont(.section).foregroundStyle(TK.textPrimary)
                Spacer()
                CatchUpButton()
            }
            .frame(minHeight: 28)
            .padding(.leading, 2)
            Button { router.go(.my) } label: {
                VStack(spacing: 0) {
                    Text("ASSIGNED TO YOU")
                        .tkFont(.chip)
                        .foregroundStyle(TK.textPrimary)
                        .padding(.vertical, 4).padding(.horizontal, 8)
                        .background(TK.surfaceDefault.opacity(0.4), in: .rect(cornerRadius: 4))
                    Gauge(pct: d.pct)
                        .frame(maxWidth: 320)
                        .overlay(alignment: .top) {
                            GeometryReader { g in
                                VStack(spacing: 4) {
                                    Text("\(Int((d.pct * 100).rounded()))%")
                                        .font(.custom("Geist-Light", size: 60, relativeTo: .largeTitle))
                                        .tracking(-3)
                                    Text("\(d.mineDone) of \(d.mineAll) done")
                                        .font(.custom("Geist-Regular", size: 14, relativeTo: .body))
                                        .tracking(-0.14)
                                }
                                .frame(maxWidth: .infinity)
                                .offset(y: g.size.height * 0.4)
                            }
                        }
                        .padding(.top, 2)
                    HStack {
                        Text("\(Text("▾").font(.system(size: 8))) \(d.mineDone) done")
                        Spacer()
                        Text("\(Text("▴").font(.system(size: 8))) \(d.mineAll - d.mineDone) open")
                    }
                    .font(.custom("Geist-Regular", size: 13, relativeTo: .footnote))
                    .padding(.horizontal, 4)
                    .padding(.top, -8)
                }
                .foregroundStyle(TK.textPrimary)
                .padding(12)
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text("\(Int((d.pct * 100).rounded())) percent done, \(d.mineDone) of \(d.mineAll) assigned to you"))
            VStack(spacing: 8) {
                statRow("triangle-alert", "OVERDUE", d.overdue.count) { dueTab = "overdue"; dueIdx = 0 }
                statRow("calendar", "DUE IN 7 DAYS", d.upcoming.count) { dueTab = "soon"; dueIdx = 0 }
            }
        }
        .padding(12)
        .background(TK.hero, in: .rect(cornerRadius: 8))
    }

    private func statRow(_ icon: String, _ label: String, _ n: Int, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                HStack(spacing: 8) {
                    TKIcon(icon, size: 13)
                    Text(label).tkFont(.chip).lineLimit(1)
                }
                Spacer(minLength: 0)
                Text("\(n) \(n == 1 ? "task" : "tasks")").font(.custom("Geist-Regular", size: 15, relativeTo: .body))
            }
            .foregroundStyle(TK.textPrimary)
            .padding(12)
            .background(TK.surfaceDefault.opacity(0.4), in: .rect(cornerRadius: 4))
        }
        .buttonStyle(.plain)
    }

    // MARK: Your tasks

    private func yourTasks(_ d: HomeData) -> some View {
        let list = d.list(tab: dueTab)
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text("YOUR TASKS").tkFont(.section).foregroundStyle(TK.textPrimary).lineLimit(1).layoutPriority(1)
                Spacer(minLength: 4)
                HStack(spacing: 2) {
                    viewToggle("focus", "CARDS", "layout-grid")
                    viewToggle("list", "LIST", "list")
                }
                .padding(2)
                .background(TK.surfacePage, in: .rect(cornerRadius: 6))
                .fixedSize()
                TKButton("See all", iconRight: "arrow-right", variant: .subtle, size: .sm) { router.go(.my) }
            }
            .frame(minHeight: 30)
            .padding(.bottom, 16)
            TKSegmented(options: [("all", "All", nil), ("overdue", "Overdue", nil), ("soon", "Due soon", nil), ("none", "No date", nil)],
                        selection: Binding(get: { dueTab }, set: { dueTab = $0; dueIdx = 0 }), size: .sm, fullWidth: true)
                .padding(.bottom, 12)
            if list.isEmpty {
                TKEmptyState(icon: "calendar", title: emptyTitle, description: emptyBody)
                Spacer(minLength: 0)
            } else if dueView == "focus" {
                FocusDeck(tasks: list, index: $dueIdx, state: engine.state)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(list.prefix(20), id: \.id) { t in DueTicket(task: t, state: engine.state) }
                    }
                    .padding(.bottom, 20)
                }
                .scrollIndicators(.hidden)
                .padding(.horizontal, -20)
                .contentMargins(.horizontal, 20, for: .scrollContent)
            }
        }
        .padding(.top, 16)
        .padding(.horizontal, 20)
        .frame(height: 460, alignment: .top)
        .frame(maxWidth: .infinity)
        .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderSubtle, lineWidth: 1))
        .clipShape(.rect(cornerRadius: 8))
    }

    private func viewToggle(_ key: String, _ label: String, _ icon: String) -> some View {
        let on = dueView == key
        return Button { dueView = key } label: {
            HStack(spacing: 8) {
                TKIcon(icon, size: 13)
                Text(label).tkFont(.chip)
            }
            .foregroundStyle(on ? TK.textPrimary : TK.textSecondary)
            .padding(.horizontal, 8)
            .frame(height: 26)
            .background(on ? TK.surfaceDefault : .clear, in: .rect(cornerRadius: 4))
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(label.capitalized))
        .accessibilityAddTraits(on ? [.isSelected] : [])
    }

    private var emptyTitle: String {
        switch dueTab {
        case "overdue": "Nothing overdue"
        case "soon": "Nothing due this week"
        case "none": "Everything has a date"
        default: "Nothing assigned to you"
        }
    }

    private var emptyBody: String {
        switch dueTab {
        case "overdue": "Every task assigned to you is still inside its due date."
        case "none": "Every open task assigned to you carries a due date."
        default: "Tasks assigned to you show up here, overdue first."
        }
    }
}

/// The values Home is built from (controller.jsx renderVals + chartsVM).
struct HomeData {
    let overdue: [Doc]
    let upcoming: [Doc]
    let noDue: [Doc]
    let mineAll: Int
    let mineDone: Int
    var pct: Double { mineAll == 0 ? 0 : Double(mineDone) / Double(mineAll) }

    init(_ s: AppState) {
        let today = T.todayISO()
        let me = s.userId
        let visible = T.visibleTasks(s, me)
        let mine = visible.filter { $0.strings("assigneeIds").contains(me) }
        let my = mine.filter { ($0.str("snoozedUntil") ?? "") <= today }
        overdue = my.filter { !$0.bool("done") && ($0.str("dueDate").map { $0 < today } ?? false) }
            .sorted { $0.string("dueDate") < $1.string("dueDate") }
        let week = T.addDays(today, 7)
        upcoming = my.filter { !$0.bool("done") && ($0.str("dueDate").map { $0 >= today && $0 <= week } ?? false) }
            .sorted { $0.string("dueDate") < $1.string("dueDate") }
        noDue = my.filter { !$0.bool("done") && ($0.str("dueDate") ?? "").isEmpty }
        mineAll = mine.count
        mineDone = mine.filter { $0.bool("done") }.count
    }

    func list(tab: String) -> [Doc] {
        switch tab {
        case "overdue": overdue
        case "soon": upcoming
        case "none": noDue
        default: overdue + upcoming + noDue
        }
    }
}

/// The colours of a task in the deck and the tickets (controller.jsx PALETTE and `look`).
enum DueLook {
    static let muted = Color(hex: 0xE3E7E4), stone = Color(hex: 0x98A19B)
    static let yellow = Color(hex: 0xE6CFA6), blue = Color(hex: 0xA9D0D4), coral = Color(hex: 0xE8A38B)
    static let coralInk = Color(hex: 0xC68577), blueInk = Color(hex: 0x7AB5BA), yellowInk = Color(hex: 0x7A6400)
    static let deckInk = Color(hex: 0x1B1A14)

    static func of(_ t: Doc, today: String = T.todayISO()) -> (fill: Color, ink: Color, chip: String) {
        guard let due = t.str("dueDate"), !due.isEmpty else { return (muted, stone, "No due date") }
        let diff = Calendar.current.dateComponents([.day], from: T.fromISO(due), to: T.fromISO(today)).day ?? 0
        if diff > 0 { return (coral, coralInk, "Overdue · \(diff) \(diff == 1 ? "day" : "days")") }
        if diff == 0 { return (yellow, yellowInk, "Due today") }
        return (blue, blueInk, "Due in \(-diff) \(diff == -1 ? "day" : "days")")
    }
}

/// The radial gauge (chartsVM): 220° sweep from 200°, radius 88 in a 240 × 164 box, 22 wide.
struct Gauge: View {
    let pct: Double

    var body: some View {
        Canvas { ctx, size in
            let k = size.width / 240
            ctx.scaleBy(x: k, y: k)
            let track = arc(0, 1), value = arc(0, max(0.001, pct))
            ctx.stroke(track, with: .color(TK.textPrimary.opacity(0.14)), style: StrokeStyle(lineWidth: 22, lineCap: .round))
            ctx.stroke(value, with: .color(TK.textPrimary), style: StrokeStyle(lineWidth: 22, lineCap: .round))
            for p in [polar(0), polar(max(0.001, pct))] {
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 7.5, y: p.y - 7.5, width: 15, height: 15)), with: .color(TK.surfaceDefault))
            }
        }
        .aspectRatio(240 / 164, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func polar(_ t: Double, _ r: Double = 88) -> CGPoint {
        let a = (200 - 220 * t) * .pi / 180
        return CGPoint(x: 120 + r * cos(a), y: 116 - r * sin(a))
    }

    private func arc(_ t0: Double, _ t1: Double) -> Path {
        var p = Path()
        let steps = max(2, Int(abs(t1 - t0) * 120))
        for i in 0...steps {
            let pt = polar(t0 + (t1 - t0) * Double(i) / Double(steps))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        return p
    }
}

/// The deck of Your tasks: the front card in its due colour, two behind it, and the next two below.
struct FocusDeck: View {
    let tasks: [Doc]
    @Binding var index: Int
    let state: AppState
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts

    var body: some View {
        let n = tasks.count
        let idx = max(0, min(index, n - 1))
        let cur = tasks[idx]
        let at = { (k: Int) in tasks[((idx + k) % n + n) % n] }
        let look = DueLook.of(cur)
        VStack(spacing: 8) {
            ZStack(alignment: .top) {
                if n > 2 {
                    RoundedRectangle(cornerRadius: 8).fill(DueLook.of(at(2)).fill).opacity(0.7)
                        .frame(height: 200).padding(.horizontal, 28)
                }
                if n > 1 {
                    RoundedRectangle(cornerRadius: 8).fill(DueLook.of(at(1)).fill)
                        .frame(height: 200).padding(.horizontal, 14).padding(.top, 12)
                }
                front(cur, look: look, pos: "\(idx + 1) OF \(n)", single: n < 2)
                    .padding(.top, 24)
                    .id(cur.id)
                    .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
            }
            .frame(height: 228)
            .padding(.top, 8)
            .padding(.bottom, 12)
            .animation(TKMotion.normal, value: idx)
            VStack(spacing: 8) {
                ForEach(0..<min(2, max(0, n - 1)), id: \.self) { k in
                    let t = at(k + 1)
                    Button { index = (idx + 1 + k) % n } label: {
                        HStack(spacing: 12) {
                            Circle().fill(DueLook.of(t).ink).frame(width: 8, height: 8)
                            Text(t.string("title")).font(.custom("Geist-Regular", size: 13, relativeTo: .subheadline)).lineLimit(1)
                                .frame(maxWidth: .infinity, alignment: .leading)
                            Text((t.str("dueDate").map { T.fmtShort($0) } ?? "No date").uppercased()).tkFont(.chip).foregroundStyle(TK.textSecondary)
                        }
                        .foregroundStyle(TK.textPrimary)
                        .padding(.vertical, 8).padding(.horizontal, 12)
                        .background(TK.row, in: .rect(cornerRadius: 6))
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
            .padding(.top, 4)
        }
        .padding(.bottom, 16)
    }

    private func front(_ t: Doc, look: (fill: Color, ink: Color, chip: String), pos: String, single: Bool) -> some View {
        let board = state.boards[t.string("boardId")]?.string("name") ?? ""
        let meta = [board, t.str("dueDate").map { "due " + T.fmtShort($0) } ?? ""].filter { !$0.isEmpty }.joined(separator: " · ")
        let n = tasks.count
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text(look.chip.uppercased()).tkFont(.chip)
                    .padding(.vertical, 4).padding(.horizontal, 8)
                    .background(.white.opacity(0.55), in: .rect(cornerRadius: 4))
                Spacer()
                Text(pos).tkFont(.chip).padding(.trailing, 4)
                deckButton("chevron-left", "Previous task") { index = ((index - 1) % n + n) % n }.opacity(single ? 0.4 : 1).disabled(single)
                deckButton("chevron-right", "Next task") { index = (index + 1) % n }.opacity(single ? 0.4 : 1).disabled(single)
            }
            Spacer(minLength: 8)
            Button { router.open(path: "/b/\(t.string("boardId"))/t/\(t.id)") } label: {
                Text(t.string("title"))
                    .font(.custom("Geist-Light", size: 28, relativeTo: .title))
                    .tracking(-1.12)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(.plain)
            Text(meta).font(.custom("Geist-Regular", size: 13, relativeTo: .footnote)).foregroundStyle(Color(hex: 0x3A392D))
                .lineLimit(1).padding(.top, 8)
            HStack(spacing: 8) {
                Button { engine.toggleDone(t.id, toasts: toasts) } label: {
                    HStack(spacing: 8) { TKIcon("check", size: 14); Text("MARK DONE").font(.custom("Geist-Medium", size: 12, relativeTo: .footnote)) }
                        .foregroundStyle(.white).frame(maxWidth: .infinity).frame(height: 36)
                        .background(DueLook.deckInk, in: .rect(cornerRadius: 6))
                }
                .buttonStyle(.plain)
                Button { router.open(path: "/b/\(t.string("boardId"))/t/\(t.id)") } label: {
                    Text("OPEN").font(.custom("Geist-Medium", size: 12, relativeTo: .footnote))
                        .padding(.horizontal, 16).frame(height: 36)
                        .background(.white.opacity(0.55), in: .rect(cornerRadius: 6))
                }
                .buttonStyle(.plain)
            }
            .padding(.top, 12)
        }
        .foregroundStyle(DueLook.deckInk)
        .padding(16)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(look.fill, in: .rect(cornerRadius: 8))
        .shadow(color: Color(hex: 0x1B1A14, opacity: 0.1), radius: 12, y: 10)
    }

    private func deckButton(_ icon: String, _ label: String, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            TKIcon(icon, size: 15).frame(width: 28, height: 28).background(.white.opacity(0.55), in: .rect(cornerRadius: 6))
        }
        .buttonStyle(.plain)
        .tkHitSlop()
        .accessibilityLabel(Text(label))
    }
}

/// A ticket in Your tasks' list view: the date stub in the due colour, the title, Mark done.
struct DueTicket: View {
    let task: Doc
    let state: AppState
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts

    var body: some View {
        let look = DueLook.of(task)
        let parts = task.str("dueDate").map { T.fmtShort($0).split(separator: " ").map(String.init) }
        let board = state.boards[task.string("boardId")]?.string("name") ?? ""
        let assignee = task.strings("assigneeIds").first.flatMap { state.users[$0] }
        HStack(spacing: 0) {
            VStack(spacing: 3) {
                if let parts { Text(parts.count > 1 ? parts[1] : parts[0]).font(.custom("Geist-Light", size: 24, relativeTo: .title2)).tracking(-0.96) }
                Text((parts?.first ?? "No date").uppercased()).font(.custom("Geist-Medium", size: 9.5, relativeTo: .caption2))
            }
            .foregroundStyle(DueLook.deckInk)
            .frame(width: 58)
            .frame(maxHeight: .infinity)
            .background(look.fill)
            VStack(alignment: .leading, spacing: 4) {
                Text(task.string("title")).font(.custom("Geist-Medium", size: 13.5, relativeTo: .subheadline)).lineLimit(1)
                Text("\(board) · \(look.chip)".uppercased()).tkFont(.chip).foregroundStyle(TK.textSecondary).lineLimit(1)
            }
            .foregroundStyle(TK.textPrimary)
            .padding(.vertical, 8).padding(.horizontal, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .leading) {
                Rectangle().stroke(style: StrokeStyle(lineWidth: 1, dash: [3, 3])).foregroundStyle(TK.textPrimary.opacity(0.2)).frame(width: 1)
            }
            HStack(spacing: 8) {
                Button { engine.toggleDone(task.id, toasts: toasts) } label: {
                    TKIcon("check", size: 13).foregroundStyle(TK.textPrimary)
                        .frame(width: 26, height: 26)
                        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(TK.textPrimary.opacity(0.2), lineWidth: 1))
                }
                .buttonStyle(.plain)
                .tkHitSlop()
                .accessibilityLabel(Text("Mark done"))
                if let a = assignee {
                    TKAvatar(name: a.string("name"), src: a.str("avatar"), color: a.str("color"), size: .sm).frame(width: 26, height: 26)
                } else {
                    Text("—").font(.custom("Geist-Medium", size: 10, relativeTo: .caption2))
                        .frame(width: 26, height: 26).background(TK.surfaceMuted, in: .circle)
                }
            }
            .padding(.trailing, 12)
        }
        .frame(minHeight: 56)
        .background(TK.row, in: .rect(cornerRadius: 7))
        .clipShape(.rect(cornerRadius: 7))
        .contentShape(.rect)
        .onTapGesture { router.open(path: "/b/\(task.string("boardId"))/t/\(task.id)") }
    }
}

/// "Catch me up" (Keni AI's summary of what changed since you last looked).
struct CatchUpButton: View {
    @Environment(Router.self) private var router

    var body: some View {
        Button { router.keniOpen = true } label: {
            HStack(spacing: 6) {
                TKIcon("keni-ai", size: 16)
                Text("Catch me up").tkFont(.control(13))
            }
            .foregroundStyle(TK.ink)
            .padding(.horizontal, 10)
            .frame(height: 28)
            .background(TK.keni, in: .rect(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TK.keniBorder, lineWidth: 1))
        }
        .buttonStyle(.plain)
        .tkHitSlop()
    }
}

/// The Inbox preview card on Home (features/HomeExtras HomeInbox). Filled in with the Inbox port.
struct HomeInboxCard: View {
    var body: some View { EmptyView() }
}

/// My home's cards (features/home/MyHome.jsx). Filled in next.
struct MyHomeCards: View {
    var body: some View { EmptyView() }
}
