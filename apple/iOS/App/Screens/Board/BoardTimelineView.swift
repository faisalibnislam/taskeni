import SwiftUI
import TaskeniKit

/// The Timeline view (`timelineVM`): 28 days across, a bar per dated task. Hold a bar and slide it to
/// move the task; hold near an end to change just the start or the due date.
struct BoardTimelineView: View {
    let data: BoardData
    let actions: BoardActions
    @State private var available: CGFloat = 0
    @State private var slide: Slide?

    struct Slide: Equatable { enum Part { case all, start, end }; var id: String; var part: Part; var days: Int }
    private let names: CGFloat = 240
    /// The line through today (red-500 at half strength).
    private static let now = Color(light: 0xCF7656, dark: 0xE09A80).opacity(0.5)

    var body: some View {
        let m = actions.model
        let tl = BoardTimelineModel(tasks: data.shown, start: m.timelineStart, today: data.today)
        let dayW = (max(980, available) - names) / CGFloat(BoardTimelineModel.count)
        VStack(alignment: .leading, spacing: 12) {
            FlexWrap(spacing: 8) {
                TKIconButton("chevron-left", label: "Earlier", variant: .secondary, size: .sm) { m.timelineStart = T.addDays(tl.start, -14) }
                TKButton("Today", size: .sm) { m.timelineStart = T.addDays(data.today, -7) }
                TKIconButton("chevron-right", label: "Later", variant: .secondary, size: .sm) { m.timelineStart = T.addDays(tl.start, 14) }
                Text(tl.range).tkFont(.label).foregroundStyle(TK.textPrimary).padding(.leading, 8).frame(maxWidth: .infinity, alignment: .leading).flex(1)
                if tl.undated > 0 { Text("\(tl.undated) without dates not shown").tkFont(.meta).foregroundStyle(TK.textTertiary) }
            }
            ScrollView(.horizontal) {
                VStack(alignment: .leading, spacing: 0) {
                    header(tl, dayW)
                    if tl.rows.isEmpty {
                        Text("No tasks with dates in this range. Add a start or due date to a task to see it here.").tkFont(.bodySm).foregroundStyle(TK.textTertiary)
                            .multilineTextAlignment(.center).padding(.horizontal, 16).padding(.vertical, 28).frame(width: available > 0 ? available : 360)
                    }
                    LazyVStack(spacing: 0) { ForEach(tl.rows) { row($0, tl, dayW) } }
                }
                .frame(width: names + dayW * CGFloat(BoardTimelineModel.count), alignment: .leading)
            }
            .scrollIndicators(.hidden)
            .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
            .scrollDisabled(slide != nil)
            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
            .clipShape(.rect(cornerRadius: 7))
            .tkCard(radius: 7, shadow: .xs)
        }
    }

    private var line: some View { Rectangle().fill(TK.borderSubtle) }

    private func header(_ tl: BoardTimelineModel, _ dayW: CGFloat) -> some View {
        HStack(spacing: 0) {
            Text("Task").tkFont(.labelSm).foregroundStyle(TK.textTertiary).padding(.horizontal, 16).frame(width: names, alignment: .leading)
            ForEach(tl.days, id: \.self) { d in
                VStack(spacing: 0) {
                    Text(T.dow[T.weekday(d)].prefix(1)).tkFont(.meta).foregroundStyle(TK.textTertiary)
                    Text("\(Int(d.suffix(2)) ?? 0)").tkFont(TKType(size: 12, weight: .medium, lineHeight: 1.3, relativeTo: .caption)).foregroundStyle(d == tl.today ? TK.textDanger : TK.textPrimary)
                }
                .lineLimit(1).minimumScaleFactor(0.7)
                .dynamicTypeSize(...DynamicTypeSize.xLarge) // the days are only so wide
                .padding(.vertical, 8).frame(width: dayW)
                .background(BoardTimelineModel.isWeekend(d) ? TK.surfaceMuted : .clear)
                .overlay(alignment: .leading) { line.frame(width: 1) }
            }
        }
        .background(TK.surfaceSubtle).overlay(alignment: .bottom) { line.frame(height: 1) }
        .accessibilityHidden(true)
    }

    private func row(_ r: BoardTimelineModel.Row, _ tl: BoardTimelineModel, _ dayW: CGFloat) -> some View {
        let t = r.task, id = t.id, days = CGFloat(BoardTimelineModel.count)
        return HStack(spacing: 0) {
            Button { actions.open(id) } label: {
                VStack(alignment: .leading, spacing: 1) {
                    Text(t.string("title")).tkFont(.bodySm).foregroundStyle(TK.textPrimary)
                    Text(data.state.lists[t.string("listId")]?.string("name") ?? "").tkFont(.meta).foregroundStyle(TK.textTertiary)
                }
                .lineLimit(1).padding(.horizontal, 16).padding(.vertical, 8).frame(width: names, alignment: .leading).contentShape(.rect)
            }
            .buttonStyle(.plain).accessibilityValue(Text(dates(t)))
            // Here and not on the whole row: on the bar, holding slides it.
            .taskContextMenu(t, selects: true)
            ZStack(alignment: .topLeading) {
                Canvas { ctx, size in
                    for i in 0..<BoardTimelineModel.count { ctx.fill(Path(CGRect(x: dayW * CGFloat(i), y: 0, width: 1, height: size.height)), with: .color(TK.borderSubtle)) }
                    if let i = tl.todayIndex { ctx.fill(Path(CGRect(x: dayW * (CGFloat(i) + 0.5), y: 0, width: 2, height: size.height)), with: .color(Self.now)) }
                }
                bar(r, dayW).offset(y: 8)
            }
            .frame(width: dayW * days, alignment: .topLeading)
        }
        .frame(minHeight: 40)
        .background(actions.model.selection.contains(id) ? TK.surfaceAccentSubtle : .clear)
        .overlay(alignment: .bottom) { line.frame(height: 1) }
        .accessibilityElement(children: .contain)
    }

    private func bar(_ r: BoardTimelineModel.Row, _ dayW: CGFloat) -> some View {
        let t = r.task
        let (fill, edge): (Color, Color) = switch r.look {
        case .done: (Color(light: 0xBEDC8C, dark: 0x283321), Color(hex: 0x92A96B))
        case .overdue: (Color(light: 0xE8A38B, dark: 0x40271F), Color(hex: 0xC68577))
        case .open: (TK.hero, Color(light: 0x1C1C19, dark: 0x1C1C19).opacity(0.14))
        }
        let s = slide?.id == t.id ? slide : nil, shift = CGFloat(s?.days ?? 0)
        let width = max(10, dayW * CGFloat(r.length) + (s?.part == .end ? shift : s?.part == .start ? -shift : 0) * dayW)
        let x = dayW * CGFloat(r.start) + (s?.part == .end ? 0 : shift) * dayW
        let names = t.strings("assigneeIds").compactMap { data.state.users[$0]?.string("name").split(separator: " ").first.map(String.init) }.joined(separator: ", ")
        // CSS cuts "Jun" to "J…" on a one-day bar, where SwiftUI would leave only the dots.
        let label = width < 44 && names.count > 2 ? names.prefix(1) + "…" : names[...]
        return Text(label).tkFont(.control(12)).foregroundStyle(TK.textPrimary).lineLimit(1)
            .fixedSize(horizontal: width < 44, vertical: false)
            .padding(.leading, 8).padding(.trailing, width < 44 ? 0 : 4).frame(width: width, height: 24, alignment: .leading).clipped()
            .background(fill, in: .rect(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(s == nil ? edge : TK.accent, lineWidth: 1))
            .overlay(alignment: .top) {
                if let s, s.days != 0 { Text(preview(t, s)).tkFont(.labelSm).foregroundStyle(TK.textInverse).fixedSize().padding(.horizontal, 6).padding(.vertical, 2).background(TK.surfaceInverse, in: .rect(cornerRadius: 4)).offset(y: -20) }
            }
            .contentShape(.rect)
            .onTapGesture { actions.open(t.id) }
            .gesture(BoardSlideGesture { slid(t, width: width, dayW, $0) })
            .offset(x: x)
            .accessibilityHidden(true)
    }

    private func slid(_ t: Doc, width: CGFloat, _ dayW: CGFloat, _ e: BoardSlideGesture.Event) {
        switch e {
        case .held(let x):
            UIImpactFeedbackGenerator(style: .medium).impactOccurred()
            // Near an end only that end moves, when the bar is wide enough to tell.
            slide = Slide(id: t.id, part: width < 48 ? .all : x < 14 ? .start : x > width - 14 ? .end : .all, days: 0)
        case .moved(let dx):
            let days = Int((dx / dayW).rounded())
            if slide?.days != days { slide?.days = days }
        case .cancelled: slide = nil
        case .ended:
            defer { slide = nil }
            guard let s = slide, s.days != 0 else { return }
            let (start, due) = moved(t, s)
            if s.part == .all, engineRepeats(t) { actions.model.dialog = .series(task: t.id, day: start ?? due ?? data.today); return }
            actions.engine.setDates(t.id, start: start, due: due, toasts: actions.toasts)
        }
    }

    private func engineRepeats(_ t: Doc) -> Bool { actions.engine.repeats(t) }

    /// The dates after a slide; an end never passes the other.
    private func moved(_ t: Doc, _ s: Slide) -> (start: String?, due: String?) { BoardTimelineModel.slide(start: t.str("startDate"), due: t.str("dueDate"), part: s.part, days: s.days) }

    private func preview(_ t: Doc, _ s: Slide) -> String {
        let (a, b) = moved(t, s)
        return [a, b].compactMap { $0 }.map { T.fmtShort($0) }.joined(separator: " – ")
    }

    private func dates(_ t: Doc) -> String { [t.str("startDate"), t.str("dueDate")].compactMap { $0 }.map { T.fmtShort($0) }.joined(separator: " – ") }
}

/// Hold, then slide sideways. UIKit's long press, so a flick across a bar still scrolls the timeline.
struct BoardSlideGesture: UIGestureRecognizerRepresentable {
    enum Event { case held(CGFloat), moved(CGFloat), ended, cancelled }
    let on: (Event) -> Void

    final class Coordinator { var start: CGFloat = 0 }
    func makeCoordinator(converter: CoordinateSpaceConverter) -> Coordinator { Coordinator() }

    func makeUIGestureRecognizer(context: Context) -> UILongPressGestureRecognizer {
        let g = UILongPressGestureRecognizer()
        g.minimumPressDuration = 0.24
        return g
    }

    func handleUIGestureRecognizerAction(_ g: UILongPressGestureRecognizer, context: Context) {
        // The bar moves with the finger, so distance is measured in the window.
        let x = g.location(in: nil).x
        switch g.state {
        case .began: context.coordinator.start = x; on(.held(context.converter.localLocation.x))
        case .changed: on(.moved(x - context.coordinator.start))
        case .ended: on(.ended)
        case .cancelled, .failed: on(.cancelled)
        default: break
        }
    }
}

extension BoardTimelineModel {
    static func slide(start: String?, due: String?, part: BoardTimelineView.Slide.Part, days: Int) -> (start: String?, due: String?) {
        let a = start.flatMap { $0.isEmpty ? nil : $0 }, b = due.flatMap { $0.isEmpty ? nil : $0 }
        switch part {
        case .all: return (a.map { T.addDays($0, days) }, b.map { T.addDays($0, days) })
        case .start:
            // A one-day bar grows a start of its own.
            let to = (a ?? b).map { T.addDays($0, days) }
            return (b.map { min(to ?? $0, $0) } ?? to, b)
        case .end:
            let to = (b ?? a).map { T.addDays($0, days) }
            return (a, a.map { max(to ?? $0, $0) } ?? to)
        }
    }
}

extension Engine {
    /// New dates from the timeline, with Undo.
    func setDates(_ id: String, start: String?, due: String?, toasts: Toasts) {
        guard let t = state.tasks[id] else { return }
        let undo = boardUndoable("New dates") { s in
            s.tasks[id]?["startDate"] = .from(start)
            s.tasks[id]?["dueDate"] = .from(due)
            s.tasks[id]?["updatedAt"] = .nowMs
            Engine.logAct(&s, id, t.str("dueDate") == due ? "moved the start date to " + T.fmtLong(start) : "moved the due date to " + T.fmtLong(due))
        }
        toasts.push(Toast(tone: .success, title: "Rescheduled to " + T.fmtLong(due ?? start), actionLabel: "Undo") { undo(toasts) })
    }
}
