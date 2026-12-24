import SwiftUI
import TaskeniKit

/// The Calendar view (BoardCalendar.jsx): month, week, or an agenda (the phone's default). Hold a task
/// and drop it on a day to reschedule; tasks without a date wait in Unscheduled.
struct BoardCalendarView: View {
    let data: BoardData
    let actions: BoardActions
    let compact: Bool
    @State private var available: CGFloat = 0

    var body: some View {
        let m = actions.model, s = data.state
        let mode = m.calMode ?? (compact ? .agenda : .month)
        // The web's calendar shows every task on the board, whatever the filters.
        let cal = BoardCalendarModel(mode: mode, anchor: m.calAnchor, today: data.today, tasks: data.all,
                                     series: s.series.values.filter { $0.str("boardId") == data.board.id })
        let side = !compact && available >= 640 + 16 + 220
        let layout = side ? AnyLayout(HStackLayout(alignment: .top, spacing: 16)) : AnyLayout(VStackLayout(alignment: .leading, spacing: 16))
        layout {
            VStack(alignment: .leading, spacing: 12) {
                bar(cal, m)
                if mode == .agenda { agenda(cal) } else { grid(cal, m) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            unscheduled(cal, m).frame(width: 260)
        }
        .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { available = $0 }
    }

    private func bar(_ cal: BoardCalendarModel, _ m: BoardModel) -> some View {
        FlowRow(spacing: 8) {
            TKSegmented(options: [(.month, "Month", nil), (.week, "Week", nil), (.agenda, "Agenda", nil)], selection: Binding(get: { cal.mode }, set: { m.calMode = $0 }))
            HStack(spacing: 4) {
                TKIconButton("chevron-left", label: "Previous", variant: .secondary, size: .sm) { m.calAnchor = cal.step(-1) }
                TKIconButton("chevron-right", label: "Next", variant: .secondary, size: .sm) { m.calAnchor = cal.step(1) }
            }
            TKButton("Today", variant: .subtle, size: .sm) { m.calAnchor = data.today }
            Text(cal.label).tkFont(TKType(size: 14, weight: .medium, lineHeight: 1.3, relativeTo: .headline)).foregroundStyle(TK.textPrimary)
                .padding(.leading, 4).accessibilityAddTraits(.isHeader)
        }
    }

    private func grid(_ cal: BoardCalendarModel, _ m: BoardModel) -> some View {
        let days = cal.days, width = max(640, available - (available >= 876 && !compact ? 276 : 0))
        return ScrollView(.horizontal) {
            VStack(spacing: 8) {
                HStack(spacing: 8) {
                    ForEach(T.dow, id: \.self) { d in
                        Text(d.uppercased()).tkFont(.eyebrow).foregroundStyle(TK.textTertiary).padding(.horizontal, 4)
                            .frame(maxWidth: .infinity, alignment: .leading).accessibilityHidden(true)
                    }
                }
                Grid(horizontalSpacing: 8, verticalSpacing: 8) {
                    ForEach(0..<(days.count / 7), id: \.self) { w in GridRow { ForEach(days[(w * 7)..<(w * 7 + 7)]) { cell($0, cal, m) } } }
                }
                // Each week as tall as its fullest day.
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(width: width)
        }
        .scrollIndicators(.hidden)
        .scrollBounceBehavior(.basedOnSize, axes: .horizontal)
        .scrollDisabled(m.drag != nil)
    }

    private func cell(_ d: BoardCalendarModel.Day, _ cal: BoardCalendarModel, _ m: BoardModel) -> some View {
        let open = m.calExpanded == d.iso, shown = open ? d.events : Array(d.events.prefix(cal.limit)), more = d.events.count - shown.count
        let target = m.drag?.date == d.iso, picked = m.calSelected == d.iso || target
        return VStack(alignment: .leading, spacing: 3) {
            HStack {
                Text("\(d.number)").tkFont(.control(12))
                    .foregroundStyle(d.today ? TK.textInverse : d.outside ? TK.textDisabled : TK.textSecondary)
                    .padding(.horizontal, 4).frame(minWidth: 22, minHeight: 22)
                    .background(d.today ? TK.surfaceInverse : .clear, in: .capsule)
                Spacer(minLength: 0)
                Button { m.dialog = .addTask(data.board.id, day: d.iso) } label: { TKIcon("plus", size: 13).foregroundStyle(TK.textTertiary).frame(width: 22, height: 22) }
                    .buttonStyle(.plain).tkHitSlop(36).accessibilityLabel(Text("Add a task on " + T.fmtLong(d.iso)))
            }
            .padding(.bottom, 2)
            ForEach(shown) { event($0, d) }
            if more > 0 || open && d.events.count > cal.limit {
                Button { m.calExpanded = open ? nil : d.iso } label: {
                    Text(open ? "Show less" : "+\(more) more").tkFont(.labelSm).foregroundStyle(TK.textSecondary).padding(.horizontal, 4).padding(.vertical, 2).contentShape(.rect)
                }
                .buttonStyle(.plain).tkHitSlop(32)
            }
            Spacer(minLength: 0)
        }
        .padding(8)
        .frame(maxWidth: .infinity, minHeight: cal.mode == .week ? 220 : 108, maxHeight: .infinity, alignment: .topLeading)
        // The day's own tap and menu sit behind its events, so holding an event lifts it.
        .background {
            RoundedRectangle(cornerRadius: 5).fill(picked ? TK.surfaceAccentSubtle : d.outside ? TK.surfaceSubtle : TK.surfaceDefault)
                .onTapGesture { m.calSelected = d.iso }
                .contextMenu {
                    BoardMenuButton("Add a task due " + T.fmtShort(d.iso), "plus") { m.dialog = .addTask(data.board.id, day: d.iso) }
                    BoardMenuButton("Add a task with details…", "plus") { actions.router.quickAdd(QuickAddDraft(boardId: data.board.id, dueDate: d.iso)) }
                }
        }
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(picked || d.today ? TK.accent : TK.borderSubtle, lineWidth: 1).allowsHitTesting(false))
        .boardZone(.day(d.iso), m.drops)
        .accessibilityElement(children: .contain).accessibilityLabel(Text(T.fmtWeekdayLong(d.iso) + (d.today ? ", today" : "") + ", " + boardPlural(d.events.count, "task")))
    }

    @ViewBuilder private func event(_ e: BoardCalendarModel.Event, _ d: BoardCalendarModel.Day) -> some View {
        let tint = TKTint.named(e.tone)
        let pill = HStack(spacing: 4) {
            Circle().fill(tint.dot).frame(width: 5, height: 5)
            if !e.time.isEmpty { Text(e.time).opacity(0.75).fixedSize() }
            Text(e.title).strikethrough(e.done).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
        }
        .tkFont(TKType(size: 11, weight: .medium, lineHeight: 1.3, relativeTo: .caption2)).foregroundStyle(tint.fg)
        .padding(.horizontal, 8).padding(.vertical, 3)
        .background(tint.bg, in: .rect(cornerRadius: 3)).opacity(e.done ? 0.55 : 1).contentShape(.rect)
        switch e.kind {
        case .task(let t):
            // A tap, not a Button: a button's press would keep the hold from lifting it.
            pill.onTapGesture { actions.open(t.id) }
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isButton).accessibilityAction { actions.open(t.id) }
                .boardDraggable("event:\(t.id)@\(d.iso)", actions.model.drops, id: t.id)
                .opacity(actions.model.drag?.id == t.id ? 0.4 : 1)
        case .projected:
            Button { actions.toasts.push(Toast(title: "Created \(BoardRecurrence.lookahead) days before it’s due")) } label: {
                pill.overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(TK.borderStrong, style: StrokeStyle(lineWidth: 1, dash: [3, 2])))
            }
            .buttonStyle(.plain)
        }
    }

    private func agenda(_ cal: BoardCalendarModel) -> some View {
        let days = cal.agenda
        return VStack(alignment: .leading, spacing: 20) {
            if days.isEmpty { TKEmptyState(icon: "calendar", title: "Nothing due in the next three weeks", description: "Tasks with due dates on this board show up here, day by day.") }
            ForEach(days) { d in
                VStack(alignment: .leading, spacing: 8) {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(d.label).tkFont(TKType(size: 13, weight: .medium, lineHeight: 1.3, relativeTo: .subheadline)).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
                        Text(boardPlural(d.tasks.count, "task")).tkFont(.meta).foregroundStyle(TK.textTertiary)
                    }
                    VStack(spacing: 0) {
                        ForEach(d.tasks, id: \.id) { t in
                            BoardRowView(card: BoardCard(t, data), showVote: false, selected: actions.model.selection.contains(t.id), onToggle: { actions.toggle(t.id) }, onOpen: { actions.open(t.id) })
                                .taskContextMenu(t, selects: true)
                        }
                    }
                    .clipShape(.rect(cornerRadius: 7))
                    .tkCard(radius: 7, shadow: nil, border: actions.model.drag?.date == d.iso ? TK.accent : TK.borderSubtle)
                    .boardZone(.day(d.iso), actions.model.drops)
                }
            }
        }
    }

    private func unscheduled(_ cal: BoardCalendarModel, _ m: BoardModel) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text("UNSCHEDULED").tkFont(.section).foregroundStyle(TK.textPrimary).accessibilityLabel(Text("Unscheduled")).accessibilityAddTraits(.isHeader)
                if !cal.unscheduled.isEmpty { Text(boardPlural(cal.unscheduled.count, "task")).tkFont(.meta).foregroundStyle(TK.textTertiary) }
            }
            .padding(.bottom, 8)
            Text("Drag a card onto a date, or use \"Set a date\".").tkFont(.meta).foregroundStyle(TK.textTertiary).padding(.bottom, 12)
            if cal.unscheduled.isEmpty { Text("Every open task has a date.").tkFont(.bodySm).foregroundStyle(TK.textTertiary) }
            LazyVStack(alignment: .leading, spacing: 8) {
                ForEach(cal.unscheduled, id: \.id) { t in
                    VStack(alignment: .leading, spacing: 4) {
                        BoardCardView(card: BoardCard(t, data), onOpen: { actions.open(t.id) }, onToggle: { actions.toggle(t.id) })
                            .boardDraggable("undated:" + t.id, m.drops, id: t.id)
                            .opacity(m.drag?.id == t.id ? 0.4 : 1)
                        TKButton("Set a date", icon: "calendar", variant: .subtle, size: .sm) { m.dialog = .setDate(task: t.id) }
                    }
                }
            }
        }
        .padding(12)
        .background(TK.surfaceMuted, in: .rect(cornerRadius: 7))
        .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(TK.borderSubtle, lineWidth: 1))
    }
}
