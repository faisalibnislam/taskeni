import SwiftUI
import TaskeniKit

/// The menu bar popover: quick add, the running timer, then Today (overdue and due today),
/// Upcoming (the next 7 days) and Inbox. Fixed size, so it never jumps while lists load.
struct MenuBarPanel: View {
    static let size = CGSize(width: 380, height: 520)
    @Namespace private var tabThumb

    enum Tab: String, CaseIterable, Identifiable {
        case today, upcoming, inbox
        var id: String { rawValue }
        var title: String {
            switch self {
            case .today: return "Today"
            case .upcoming: return "Upcoming"
            case .inbox: return "Inbox"
            }
        }
        /// 1–3, with ⌃⌘.
        var shortcutKey: KeyEquivalent {
            KeyEquivalent(Character(String((Tab.allCases.firstIndex(of: self) ?? 0) + 1)))
        }
    }

    let model: AppModel
    let focus: QuickAddFocus
    let close: () -> Void

    @AppStorage("menuBarTab") private var tab: Tab = .today
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.hasToken {
                QuickAddBar(model: model, focus: focus, open: open)
                    .padding(.horizontal, 12)
                    .padding(.bottom, 12)
                if let timer = model.timer {
                    TimerCard(timer: timer)
                        .padding(.horizontal, 12)
                        .padding(.bottom, 12)
                        .transition(.opacity)
                }
                tabBar
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                Divider()
                content
                    // Rows coming and going (a refresh, a reschedule) ease into place; switching
                    // tabs leaves the IDs alone, so it stays instant.
                    .tkAnimation(MacTheme.Motion.normal, value: rowIDs)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                linkPrompt
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            footer
        }
        // The timer card fades in or out and the lists under it ease to their new place.
        .tkAnimation(MacTheme.Motion.normal, value: model.timer != nil)
        .frame(width: Self.size.width, height: Self.size.height)
        // Solid, so the desktop doesn't show through the glass popover.
        .background(Color(nsColor: .windowBackgroundColor))
        .onExitCommand(perform: close)
        .background {
            // ⌃⌘1–⌃⌘3 switch tabs: the main menu has ⌘1–⌘5 (board views) and ⌥⌘1–⌥⌘9 (Go > boards).
            ForEach(Tab.allCases) { t in
                Button("") { tab = t }
                    .keyboardShortcut(t.shortcutKey, modifiers: [.command, .control])
                    .hidden()
            }
        }
    }

    private func open(_ url: URL) {
        close()
        (NSApp.delegate as? AppDelegate)?.open(url)
    }

    private var isLoading: Bool { model.isLoadingBoards || model.isLoadingDue || model.isLoadingInbox }

    // MARK: header & footer

    private var header: some View {
        HStack(spacing: 8) {
            Image("Mark")
                .resizable()
                .renderingMode(.template)
                .frame(width: 16, height: 16)
                .accessibilityHidden(true)
            Text("Taskeni").font(.system(size: 13, weight: .semibold))
            if let ws = model.workspaceName {
                Text(ws)
                    .font(.system(size: 13))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if model.hasToken {
                Button {
                    Task { await model.refreshAll() }
                } label: {
                    Group {
                        if isLoading { ProgressView().controlSize(.mini) } else { Image(systemName: "arrow.clockwise") }
                    }
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .foregroundStyle(.secondary)
                .disabled(isLoading)
                .keyboardShortcut("r", modifiers: .command)
                .help("Refresh (⌘R)")
                .accessibilityLabel(isLoading ? "Refreshing" : "Refresh")
            }
        }
        .padding(.horizontal, 16)
        .padding(.top, 12)
        .padding(.bottom, 12)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button {
                close()
                (NSApp.delegate as? AppDelegate)?.showMainWindow()
            } label: {
                Label("Open Taskeni", systemImage: "macwindow")
            }
            .buttonStyle(.plain)
            .keyboardShortcut("o", modifiers: .command)
            .help("Open the Taskeni window (⌘O)")

            Spacer()

            if model.hasToken, model.doneToday > 0 {
                Text(model.doneToday == 1 ? "1 done today" : "\(model.doneToday) done today")
                    .foregroundStyle(.tertiary)
            }

            Menu {
                Button("Settings…") {
                    close()
                    (NSApp.delegate as? AppDelegate)?.showSettings()
                }
                .keyboardShortcut(",", modifiers: .command)
                Divider()
                Button("Quit Taskeni") { NSApp.terminate(nil) }
                    .keyboardShortcut("q", modifiers: .command)
            } label: {
                Image(systemName: "gearshape")
                    .frame(width: 24, height: 24)
                    .contentShape(Rectangle())
            }
            .menuStyle(.button)
            .buttonStyle(.plain)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("Settings and quit")
            .accessibilityLabel("Settings and quit")
        }
        .font(.system(size: 12))
        .foregroundStyle(.secondary)
        .padding(.horizontal, 16)
        .frame(height: 40)
    }

    // MARK: tabs

    private var tabBar: some View {
        HStack(spacing: 4) {
            ForEach(Tab.allCases) { t in
                Button { tab = t } label: {
                    HStack(spacing: 4) {
                        Text(t.title)
                        if let n = count(t), n > 0 {
                            Text("\(n)")
                                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .padding(.horizontal, 4)
                                .frame(minWidth: 16, minHeight: 16)
                                .background {
                                    Capsule().fill(t == .today && openOverdue > 0 ? Color.red.opacity(0.18) : Color.primary.opacity(0.08))
                                }
                        }
                    }
                    // One weight for every tab, so labels don't change width; the thumb and the
                    // text colour show the selection.
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(tab == t ? .primary : .secondary)
                    .frame(maxWidth: .infinity)
                    .frame(height: 28)
                    // Where the thumb sits under this tab.
                    .matchedGeometryEffect(id: t, in: tabThumb)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .help("\(t.title) (⌃⌘\(String(t.shortcutKey.character)))")
                .accessibilityAddTraits(tab == t ? .isSelected : [])
            }
        }
        .background {
            // One persistent thumb that follows the selected tab's frame, so a quick ⌃⌘1→2→3
            // retargets it mid-flight. With Reduce Motion it takes a new identity per tab instead,
            // so it fades from one tab to the next rather than sliding.
            let thumb = RoundedRectangle(cornerRadius: MacTheme.R.segmentThumb, style: .continuous)
            thumb
                .fill(Color(nsColor: .controlBackgroundColor))
                .overlay {
                    if contrast == .increased { thumb.strokeBorder(Color.primary.opacity(0.5), lineWidth: 1) }
                }
                .shadow(color: .black.opacity(0.12), radius: 1, y: 0.5)
                .matchedGeometryEffect(id: tab, in: tabThumb, isSource: false)
                .id(reduceMotion ? tab : nil)
                .transition(.opacity)
        }
        // Track 5 - padding 2 = thumb 3: concentric corners.
        .padding(2)
        .background {
            RoundedRectangle(cornerRadius: MacTheme.R.segmentTrack, style: .continuous)
                .fill(Color.primary.opacity(contrast == .increased ? 0.14 : 0.06))
        }
        // Clicks and ⌃⌘1–3 alike: the thumb moves on the shared spring (a quick fade with Reduce Motion).
        .tkAnimation(MacTheme.Motion.spring, value: tab)
    }

    /// Every row the lists can show, so rows arriving or leaving animate.
    private var rowIDs: [String] {
        (model.overdue + model.today + model.upcoming).map(\.id) + model.inbox.map(\.id)
    }

    private var openOverdue: Int { model.overdue.filter { !$0.done }.count }

    private func count(_ t: Tab) -> Int? {
        switch t {
        case .today: return openOverdue + model.today.filter { !$0.done }.count
        case .upcoming: return model.upcoming.filter { !$0.done }.count
        case .inbox: return nil
        }
    }

    // MARK: lists

    @ViewBuilder private var content: some View {
        switch tab {
        case .today: todayList
        case .upcoming: upcomingList
        case .inbox: inboxList
        }
    }

    private var todayList: some View {
        list(error: model.dueError, loaded: model.dueLoadedAt != nil, empty: model.overdue.isEmpty && model.today.isEmpty,
             emptyIcon: "checkmark.circle", emptyTitle: "All clear", emptyText: "Nothing overdue or due today.") {
            if !model.overdue.isEmpty {
                section("Overdue", count: openOverdue, tint: .red) {
                    ForEach(model.overdue) { MenuTaskRow(task: $0, model: model, showsDay: true, open: open) }
                }
            }
            if !model.today.isEmpty {
                // With nothing overdue the tab already says "Today".
                if model.overdue.isEmpty {
                    VStack(spacing: 0) {
                        ForEach(model.today) { MenuTaskRow(task: $0, model: model, open: open) }
                    }
                    .padding(.top, 8)
                } else {
                    section("Today", count: model.today.filter { !$0.done }.count) {
                        ForEach(model.today) { MenuTaskRow(task: $0, model: model, open: open) }
                    }
                }
            }
        }
    }

    /// The next 7 days, one section per day.
    private var upcomingList: some View {
        let days = Dictionary(grouping: model.upcoming) { $0.dueDate ?? "" }
        return list(error: model.dueError, loaded: model.dueLoadedAt != nil, empty: model.upcoming.isEmpty,
                    emptyIcon: "calendar", emptyTitle: "Nothing coming up", emptyText: "Nothing due in the next 7 days.") {
            ForEach(days.keys.sorted(), id: \.self) { day in
                section(day.isEmpty ? "No date" : DueDay.name(day, today: model.todayISO), detail: day.isEmpty ? nil : DueDay.short(day)) {
                    ForEach(days[day] ?? []) { MenuTaskRow(task: $0, model: model, open: open) }
                }
            }
        }
    }

    private var inboxList: some View {
        list(error: model.inboxError, loaded: model.inboxLoadedAt != nil, empty: model.inbox.isEmpty,
             emptyIcon: "tray", emptyTitle: "You're all caught up", emptyText: "New comments, mentions and assignments show up here.") {
            VStack(spacing: 0) {
                ForEach(model.inbox) { n in
                    MenuInboxRow(item: n) { open(model.openNotification(n)) }
                }
            }
            .padding(.top, 4)
            Button("Show All in Taskeni") { open(model.server.appURL(path: "/inbox")) }
                .buttonStyle(.link)
                .font(.caption)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
        }
    }

    private func list<Rows: View>(error: String?, loaded: Bool, empty: Bool, emptyIcon: String, emptyTitle: String, emptyText: String,
                                  @ViewBuilder rows: () -> Rows) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let error {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(.horizontal, 8)
                        .padding(.top, 8)
                }
                if empty {
                    if loaded || error != nil {
                        emptyState(icon: emptyIcon, title: emptyTitle, text: emptyText)
                    } else {
                        ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(.top, 64)
                    }
                } else {
                    rows()
                }
            }
            .padding(.horizontal, 8)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.automatic)
    }

    private func section<Rows: View>(_ title: String, count: Int? = nil, detail: String? = nil, tint: Color = .secondary,
                                     @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(title).foregroundStyle(tint)
                if let count, count > 0 { Text("\(count)").monospacedDigit().foregroundStyle(.tertiary) }
                Spacer()
                if let detail { Text(detail).foregroundStyle(.tertiary) }
            }
            .font(.system(size: 11, weight: .semibold))
            .padding(.horizontal, 8)
            .padding(.top, 12)
            .padding(.bottom, 4)
            rows()
        }
    }

    private func emptyState(icon: String, title: String, text: String) -> some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.system(size: 28, weight: .light))
                .foregroundStyle(MacTheme.accentColor)
            Text(title).font(.system(size: 13, weight: .semibold))
            Text(text)
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 64)
        .padding(.horizontal, 24)
    }

    // MARK: not linked

    private var linkPrompt: some View {
        VStack(spacing: 12) {
            Image("Mark")
                .resizable()
                .renderingMode(.template)
                .frame(width: 40, height: 40)
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            Text("Link your Taskeni account").font(.system(size: 15, weight: .semibold))
            Text("Sign in to Taskeni in the main window. The menu bar, Shortcuts and the share extension then work too.")
                .font(.callout)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Link This Mac…") {
                close()
                (NSApp.delegate as? AppDelegate)?.requestLink(nil)
            }
            .buttonStyle(.borderedProminent)
            .controlSize(.large)
            .tint(MacTheme.buttonColor)
            .foregroundStyle(MacTheme.onButtonColor)
        }
        .padding(32)
    }
}

/// The web app's running time-tracking timer, with Stop.
private struct TimerCard: View {
    let timer: TimerInfo

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "timer")
                .font(.system(size: 14))
                .foregroundStyle(MacTheme.accentColor)
                .symbolEffect(.pulse, options: .repeating)
            VStack(alignment: .leading, spacing: 2) {
                Text(timer.taskTitle).font(.system(size: 13)).lineLimit(1)
                HStack(spacing: 4) {
                    Text(timer.taskKey)
                    Text("·")
                    Text(timerInterval: timer.startedAt...Date.distantFuture, countsDown: false).monospacedDigit()
                }
                .font(.caption)
                .foregroundStyle(.secondary)
            }
            Spacer()
            Button("Stop") { (NSApp.delegate as? AppDelegate)?.statusItem.stopTimer() }
                .controlSize(.small)
                .help("Stop the timer on \(timer.taskKey)")
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background {
            RoundedRectangle(cornerRadius: MacTheme.R.banner, style: .continuous).fill(MacTheme.accentColor.opacity(0.14))
        }
    }
}
