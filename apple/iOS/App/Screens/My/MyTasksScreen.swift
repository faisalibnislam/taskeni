import SwiftUI

/// My tasks (generated/ScrMy.jsx + controller.jsx `myVM`): filters, sort, and the tasks assigned
/// to me grouped by when they're due, or as an agenda of the days around today. A long press opens
/// the task's menu; "Add to selection" there starts the selection bar.
struct MyTasksScreen: View {
    @Environment(Engine.self) private var engine
    @State private var menus = WorkMenuState()
    @State private var ui = WorkUI.shared

    var body: some View {
        let s = engine.state
        let m = MyTasksModel(s, ui.my)
        Page {
            FlexWrap(spacing: 16, align: .bottom) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(m.eyebrow.uppercased()).workFont(.eyebrow, line: 1.3).foregroundStyle(TK.textTertiary)
                    WorkHeading("My tasks")
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .flex(1, basis: 220)
                TKSegmented(options: [("list", "List", nil), ("calendar", "Calendar", nil)], selection: $ui.my.view)
            }
            .padding(.bottom, 20)

            FlexWrap(spacing: 12) {
                FilterMultiSelect(placeholder: "All boards", options: FilterOption.boards(m.boards), selection: $ui.my.boards, width: 220)
                FilterMultiSelect(placeholder: "Any priority", options: TKPriority.allCases.reversed().map { FilterOption(value: $0.rawValue, label: $0.label) },
                                  selection: $ui.my.priority, width: 200)
                TKSortMenu(options: MyTasksModel.sorts, selection: $ui.my.sort)
                if m.filtered {
                    TKButton("Clear filters", icon: "x", variant: .subtle, size: .sm) { ui.my.boards = []; ui.my.priority = [] }
                }
                FlexSpace()
                Text(m.countLabel).workFont(.meta).foregroundStyle(TK.textTertiary)
            }
            .padding(.bottom, 16)

            if ui.my.view == "calendar" {
                LazyVStack(alignment: .leading, spacing: 20) { ForEach(m.agenda) { MyTasksSection(section: $0, day: true) } }
            } else {
                let groups = m.groups
                if groups.isEmpty {
                    DashedEmpty(icon: "circle-check", title: m.filtered ? "No tasks match those filters" : "Nothing is assigned to you",
                                text: m.filtered ? "Clear a filter to widen the results." : "When a teammate assigns you a task it shows up here, grouped by when it is due.")
                }
                LazyVStack(alignment: .leading, spacing: 24) { ForEach(groups) { MyTasksSection(section: $0) } }
            }
        }
        .overlay(alignment: .bottom) { WorkBulkBar(menus: menus).animation(TKMotion.normal, value: menus.selected) }
        .workMenus(menus)
        .onAppear { ui.bind(s) }
    }
}

/// One group or day: its title and count, then the rows in a card.
private struct MyTasksSection: View {
    let section: MyTasksModel.Section
    var day = false
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @Environment(WorkMenuState.self) private var menus: WorkMenuState?

    var body: some View {
        let s = engine.state
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: day ? 8 : 12) {
                Text(section.title).workFont(day ? .control(13) : .label).foregroundStyle(day ? TK.textPrimary : TK.textSecondary)
                Text(section.count).workFont(day ? .meta : .labelSm).foregroundStyle(TK.textTertiary)
            }
            .padding(.bottom, day ? 8 : 12)
            .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
            LazyVStack(spacing: 0) {
                ForEach(section.rows, id: \.id) { t in
                    let on = menus?.selected.contains(t.id) ?? false
                    TKTaskRow(task: TaskVM(t, in: s), parent: WorkText.parentLabel(s, t)) {
                        engine.toggleDone(t.id, toasts: toasts)
                    } onOpen: {
                        // While tasks are being picked, a tap adds or removes (⌘-click on the web).
                        if let menus, !menus.selected.isEmpty { menus.toggle(t.id) } else { router.openTask(t.id, engine) }
                    }
                    .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                    .overlay { if on { RoundedRectangle(cornerRadius: 6).strokeBorder(TK.accent, lineWidth: 2) } }
                    .overlay(alignment: .topLeading) { if on { mark } }
                    .background(TK.surfaceDefault)
                    .accessibilityAddTraits(on ? .isSelected : [])
                    .workTaskMenu(t.id, selects: true)
                }
            }
            .padding(1)
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 7))
            .clipShape(.rect(cornerRadius: 7))
            .overlay(RoundedRectangle(cornerRadius: 7).strokeBorder(TK.borderSubtle, lineWidth: 1))
            .tkShadow(.xs)
        }
    }

    private var mark: some View {
        TKIcon("check", size: 10, strokeWidth: 3).foregroundStyle(TK.textInverse)
            .frame(width: 18, height: 18).background(TK.accent, in: .circle).offset(x: -4, y: -4)
            .accessibilityHidden(true)
    }
}

/// A page's title on the web's line height (1.1), which Geist's own is taller than.
struct WorkHeading: View {
    let text: String
    @Environment(\.pageWidth) private var width

    init(_ text: String) { self.text = text }

    var body: some View {
        Text(text).workFont(PageTitle.type(width), line: 1.1).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
    }
}

/// The page title (type-title-lg: 18 on phones up to 30 on wide screens, tracking-display).
enum PageTitle {
    static func type(_ width: CGFloat) -> TKType {
        TKType(size: min(30, max(18, width * 0.014 + 12)), weight: .light, lineHeight: 1.1, tracking: -0.055, relativeTo: .title)
    }
}
