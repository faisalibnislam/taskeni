import SwiftUI

/// Home (generated/ScrHome.jsx): At a glance with the gauge, Your tasks (a deck of cards or a list)
/// and the Inbox preview in one wrapping row, then the cards about my own work (MyHomeCards).
struct HomeScreen: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @State private var menus = WorkMenuState()

    var body: some View {
        let data = HomeData(engine.state)
        Page {
            FlexWrap(spacing: 16, align: .stretch) {
                HomeGlance(data: data).flex(1, basis: 270)
                HomeYourTasks(data: data).flex(2, basis: 340)
                HomeInboxCard().flex(1.3, basis: 300)
            }
            .padding(.bottom, 16)
            MyHomeCards()
        }
        .workMenus(menus)
        .onAppear { WorkUI.shared.bind(engine.state) }
        // A task opens over Home, as on the web; anything else leaves it.
        .onDisappear { if !router.current.isTask { engine.workLeftHome() } }
    }
}

/// "At a glance": the gauge of my tasks done, and two counts that filter Your tasks.
private struct HomeGlance: View {
    let data: HomeData
    @Environment(Router.self) private var router

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            FlexWrap(spacing: 8) {
                Text("AT A GLANCE").workFont(.section).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
                    .frame(maxWidth: .infinity, alignment: .leading).flex(1)
                CatchUpButton()
            }
            .frame(minHeight: 28)
            .padding(.leading, 2)
            Button { router.go(.my) } label: { gauge }
                .buttonStyle(.plain)
                .fixedSize(horizontal: false, vertical: true)
                .accessibilityLabel(Text("\(data.pctLabel) done, \(data.mineDone) of \(data.mineAll) assigned to you"))
            VStack(spacing: 8) {
                stat("triangle-alert", "Overdue", data.overdueCount, tab: "overdue")
                stat("calendar", "Due in 7 days", data.soonCount, tab: "soon")
            }
            .frame(maxHeight: .infinity, alignment: .bottom)
        }
        .padding(13)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(TK.hero, in: .rect(cornerRadius: 8))
    }

    private var gauge: some View {
        VStack(spacing: 0) {
            Text("ASSIGNED TO YOU").workFont(.chip)
                .padding(.vertical, 4).padding(.horizontal, 8)
                .background(TK.surfaceDefault.opacity(0.4), in: .rect(cornerRadius: 4))
            Gauge(pct: data.pct)
                .frame(maxWidth: 320)
                .overlay {
                    GeometryReader { g in
                        VStack(spacing: 4) {
                            Text(data.pctLabel).workFont(TKType(size: 60, weight: .light, lineHeight: 1, tracking: -0.05, relativeTo: .largeTitle))
                            Text("\(data.mineDone) of \(data.mineAll) done").workFont(TKType(size: 14, weight: .regular, lineHeight: 1.2, tracking: -0.01, relativeTo: .body))
                        }
                        .lineLimit(1).minimumScaleFactor(0.6)
                        .frame(maxWidth: .infinity)
                        .offset(y: g.size.height * 0.4)
                    }
                }
                .padding(.top, 2)
            HStack {
                mark(up: false, "\(data.mineDone) done")
                Spacer()
                mark(up: true, "\(data.mineAll - data.mineDone) open")
            }
            .padding(.horizontal, 4)
            .padding(.top, -8)
        }
        .foregroundStyle(TK.textPrimary)
        .padding(12)
        .frame(maxWidth: .infinity)
        .contentShape(.rect)
    }

    /// The small ▾ and ▴ beside the counts, drawn (Geist has no such glyphs).
    private func mark(up: Bool, _ text: String) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 4.5) {
            Path { p in
                p.move(to: CGPoint(x: 0, y: up ? 3.4 : 0)); p.addLine(to: CGPoint(x: 3.8, y: up ? 3.4 : 0)); p.addLine(to: CGPoint(x: 1.9, y: up ? 0 : 3.4)); p.closeSubpath()
            }
            .fill(TK.textPrimary).frame(width: 3.8, height: 3.4)
            .alignmentGuide(.firstTextBaseline) { $0.height + 1.8 }
            Text(text).workFont(TKType(size: 13, weight: .regular, lineHeight: 1, relativeTo: .footnote)).lineLimit(1)
        }
    }

    private func stat(_ icon: String, _ label: String, _ n: Int, tab: String) -> some View {
        Button { WorkUI.shared.home.tab = tab; WorkUI.shared.home.index = 0 } label: {
            HStack(spacing: 12) {
                HStack(spacing: 8) { TKIcon(icon, size: 13); Text(label.uppercased()).workFont(.chip).lineLimit(1) }
                Spacer(minLength: 0)
                Text("\(n) \(n == 1 ? "task" : "tasks")").workFont(TKType(size: 15, weight: .regular, lineHeight: 1, relativeTo: .body)).fixedSize()
            }
            .foregroundStyle(TK.textPrimary)
            .padding(12)
            .background(TK.surfaceDefault.opacity(0.4), in: .rect(cornerRadius: 4))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .tkHitSlop()
        .accessibilityLabel(Text("\(label): \(n) \(n == 1 ? "task" : "tasks")"))
        .accessibilityHint(Text("Shows them in Your tasks"))
    }
}

/// "Your tasks": always 460 tall, so switching views never moves the page.
private struct HomeYourTasks: View {
    let data: HomeData
    @Environment(Router.self) private var router
    @State private var ui = WorkUI.shared
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let list = data.list(tab: ui.home.tab)
        VStack(alignment: .leading, spacing: 0) {
            FlexWrap(spacing: 4) {
                Text("YOUR TASKS").workFont(.section).foregroundStyle(TK.textPrimary).lineLimit(1).fixedSize().accessibilityAddTraits(.isHeader)
                FlexSpace()
                HStack(spacing: 2) {
                    toggle("focus", "Cards", "layout-grid")
                    toggle("list", "List", "list")
                }
                .padding(2)
                .background(TK.surfacePage, in: .rect(cornerRadius: 6))
                TKButton("See all", iconRight: "arrow-right", variant: .subtle, size: .sm) { router.go(.my) }
            }
            .frame(minHeight: 30)
            .padding(.bottom, 16)
            WorkSegmented(options: [("all", "All", nil), ("overdue", "Overdue", nil), ("soon", "Due soon", nil), ("none", "No date", nil)],
                        selection: Binding(get: { ui.home.tab }, set: { ui.home.tab = $0; ui.home.index = 0 }))
                .padding(.bottom, 12)
            if list.isEmpty {
                let e = HomeData.empty(tab: ui.home.tab)
                TKEmptyState(icon: "calendar", title: e.title, description: e.text)
            } else if ui.home.view == "focus" {
                HomeDeck(tasks: list, index: $ui.home.index)
            } else {
                HomeTickets(tasks: Array(list.prefix(20)))
            }
            Spacer(minLength: 0)
        }
        .padding(.top, 17).padding(.horizontal, 21)
        .frame(maxWidth: .infinity)
        .homeCardHeight(textSize)
        .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
        .clipShape(.rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderSubtle, lineWidth: 1))
    }

    private func toggle(_ key: String, _ label: String, _ icon: String) -> some View {
        let on = ui.home.view == key
        return Button { ui.home.view = key } label: {
            HStack(spacing: 8) { TKIcon(icon, size: 13); Text(label.uppercased()).workFont(.chip) }
                .foregroundStyle(on ? TK.textPrimary : TK.textSecondary)
                .padding(.horizontal, 8).frame(minHeight: 26)
                .background(on ? TK.surfaceDefault : .clear, in: .rect(cornerRadius: 4))
                .contentShape(.rect)
        }
        .buttonStyle(.plain)
        .fixedSize()
        .tkHitSlop()
        .accessibilityLabel(Text(label))
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}

/// The radial gauge (chartsVM): 220° sweep from 200°, radius 88 in a 240 × 164 box, 22 wide.
struct Gauge: View {
    let pct: Double

    var body: some View {
        Canvas { ctx, size in
            let k = size.width / 240
            ctx.scaleBy(x: k, y: k)
            let stroke = StrokeStyle(lineWidth: 22, lineCap: .round)
            ctx.stroke(arc(0, 1), with: .color(TK.textPrimary.opacity(0.14)), style: stroke)
            ctx.stroke(arc(0, max(0.001, pct)), with: .color(TK.textPrimary), style: stroke)
            for p in [polar(0), polar(max(0.001, pct))] {
                ctx.fill(Path(ellipseIn: CGRect(x: p.x - 7.5, y: p.y - 7.5, width: 15, height: 15)), with: .color(TK.surfaceDefault))
            }
        }
        .aspectRatio(240 / 164, contentMode: .fit)
        .accessibilityHidden(true)
    }

    private func polar(_ t: Double) -> CGPoint {
        let a = (200 - 220 * t) * .pi / 180
        return CGPoint(x: 120 + 88 * cos(a), y: 116 - 88 * sin(a))
    }

    private func arc(_ t0: Double, _ t1: Double) -> Path {
        Path { p in
            let steps = max(2, Int(abs(t1 - t0) * 120))
            p.addLines((0...steps).map { polar(t0 + (t1 - t0) * Double($0) / Double(steps)) })
        }
    }
}
