import AppKit
import SwiftUI
import TaskeniKit

/// The menu bar popover: quick add, the running timer, then Today (overdue and due today),
/// Upcoming (the next 7 days) and Inbox. A fixed size, so it never jumps while lists load. The
/// popover brings the system's Liquid Glass; the content draws no backgrounds of its own on it.
struct MenuBarPanel: View {
    static let size = CGSize(width: 380, height: 540)

    @Bindable var model: MenuBarModel
    @Bindable var composer: MenuQuickAddComposer
    let close: () -> Void

    @FocusState private var fieldFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        VStack(spacing: 0) {
            header
            if model.isSignedIn {
                quickAdd
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                if let timer = model.timer {
                    MenuTimerCard(timer: timer) { Task { await model.stopTimer() } }
                        .padding(.horizontal, 12)
                        .padding(.bottom, 10)
                        .transition(reduce ? .opacity : .move(edge: .top).combined(with: .opacity))
                }
                tabs
                    .padding(.horizontal, 12)
                    .padding(.bottom, 8)
                Divider()
                // The lists are content: they sit on the content surface, not on the popover's glass,
                // so what's behind the popover never shows through rows of text.
                content
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(Palette.surface)
            } else {
                signedOut
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
            Divider()
            footer
        }
        // The timer card arriving or leaving eases the lists under it (a fade with Reduce Motion).
        .motion(Motion.standard, value: model.timer?.key)
        .frame(width: Self.size.width, height: Self.size.height)
        .onExitCommand(perform: close)
        .background {
            // ⌃⌘1–⌃⌘3 switch tabs, ⌘R refreshes.
            ForEach(MenuBarModel.Tab.allCases) { t in
                Button("") { model.tab = t }
                    .keyboardShortcut(t.shortcut, modifiers: [.command, .control])
                    .hidden()
            }
        }
        .onChange(of: model.focusRequest) { _, _ in fieldFocused = true }
        .menuBarDebugTypeSize()
        .accessibilityElement(children: .contain)
        .accessibilityIdentifier("menubar.panel")
    }

    // MARK: header and footer

    private var header: some View {
        HStack(spacing: 8) {
            Image("Mark")
                .resizable()
                .renderingMode(.template)
                .frame(width: 16, height: 16)
                .foregroundStyle(Palette.ink)
                .accessibilityHidden(true)
            Text("Taskeni").font(.dialogHeading)
            if let ws = model.workspaceName, model.isSignedIn {
                Text(ws)
                    .foregroundStyle(Palette.secondary)
                    .lineLimit(1)
            }
            Spacer()
            if model.isSignedIn {
                Button {
                    Task { await model.refresh() }
                } label: {
                    if model.isRefreshing {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(lucide: "rotate-ccw", size: 14)
                    }
                }
                .buttonStyle(.borderless)
                .disabled(model.isRefreshing)
                .keyboardShortcut("r", modifiers: .command)
                .help("Refresh (⌘R)")
                .accessibilityLabel(model.isRefreshing ? "Refreshing" : "Refresh")
            }
            Menu {
                Button("Open Taskeni") { openTaskeni() }
                    .keyboardShortcut("o", modifiers: .command)
                Button("Quick Add…") {
                    close()
                    MacAppDelegate.shared?.showQuickAddBar()
                }
                Divider()
                Button("Settings…") {
                    close()
                    MenuBarController.openSettings()
                }
                .keyboardShortcut(",", modifiers: .command)
                Divider()
                Button("Quit Taskeni") { NSApp.terminate(nil) }
                    .keyboardShortcut("q", modifiers: .command)
            } label: {
                Image(lucide: "ellipsis", size: 14)
            }
            .menuStyle(.button)
            .buttonStyle(.borderless)
            .menuIndicator(.hidden)
            .fixedSize()
            .help("More")
            .accessibilityLabel("More")
            .accessibilityIdentifier("menubar.more")
        }
        .padding(.horizontal, 14)
        .padding(.top, 12)
        .padding(.bottom, 10)
    }

    private var footer: some View {
        HStack(spacing: 8) {
            Button { openTaskeni() } label: {
                Label("Open Taskeni", lucide: "panel-right")
            }
            .buttonStyle(.borderless)
            .help("Open the Taskeni Window (⌘O)")
            .accessibilityIdentifier("menubar.openTaskeni")
            Spacer()
            if model.isSignedIn, model.doneToday > 0 {
                Text(model.doneToday == 1 ? "1 done today" : "\(model.doneToday) done today")
                    .foregroundStyle(Palette.tertiary)
            }
        }
        .font(.callout)
        .foregroundStyle(Palette.secondary)
        .padding(.horizontal, 14)
        .frame(minHeight: 38)
    }

    private func openTaskeni() {
        close()
        MacAppDelegate.shared?.showMainWindow()
    }

    // MARK: quick add

    private var quickAdd: some View {
        let parsed = composer.parsed
        return VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Group {
                    if composer.status == .sending {
                        ProgressView().controlSize(.small)
                    } else {
                        Image(lucide: "plus", size: 15)
                    }
                }
                .frame(width: 16, height: 16)
                .foregroundStyle(Palette.secondary)
                .accessibilityHidden(true)

                TextField("New Task", text: $composer.text, prompt: Text("Add a task…"))
                    .help("Type a task. Dates, times, !priority, #labels and @people are understood.")
                    .textFieldStyle(.plain)
                    .focused($fieldFocused)
                    .onSubmit { Task { await composer.add() } }
                    .disabled(composer.status == .sending)
                    .accessibilityIdentifier("menubar.quickadd")

                MenuBoardPill(composer: composer) { fieldFocused = true }
            }
            .padding(.leading, 10)
            .padding(.trailing, 5)
            .frame(minHeight: 34)
            .background(Palette.track, in: RoundedRectangle(cornerRadius: 9, style: .continuous))
            .overlay {
                RoundedRectangle(cornerRadius: 9, style: .continuous)
                    .strokeBorder(fieldFocused ? Palette.accent.opacity(0.5) : .clear, lineWidth: 1)
            }

            if !parsed.tokens.isEmpty {
                MenuQuickAddChips(tokens: parsed.tokens)
                    .transition(.opacity)
            }
            MenuQuickAddStatusLine(status: composer.status) { key in
                close()
                model.open(key)
            }
            .transition(.opacity)
        }
        .motion(Motion.snappy, value: parsed.tokens.isEmpty)
        .motion(Motion.standard, value: composer.status)
    }

    // MARK: tabs

    /// The system segmented control: its thumb slides between tabs (and fades with Reduce Motion).
    private var tabs: some View {
        Picker("Show", selection: $model.tab) {
            ForEach(MenuBarModel.Tab.allCases) { t in
                let n = model.count(t)
                Text(n > 0 ? "\(t.title)  \(n)" : t.title)
                    .monospacedDigit()
                    .tag(t)
                    .help("\(t.title) (⌃⌘\(String(t.shortcut.character)))")
            }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .controlSize(.large)
        .accessibilityIdentifier("menubar.tabs")
    }

    // MARK: lists

    @ViewBuilder private var content: some View {
        switch model.tab {
        case .today: todayList
        case .upcoming: upcomingList
        case .inbox: inboxList
        }
    }

    private var todayList: some View {
        let overdue = model.overdue, today = model.dueToday
        return list(empty: overdue.isEmpty && today.isEmpty, emptyIcon: "circle-check", emptyTitle: "All Clear",
                    emptyText: "Nothing overdue or due today.") {
            if !overdue.isEmpty {
                section("Overdue", count: MenuBarModel.openCount(overdue), tint: Palette.danger) {
                    ForEach(overdue, id: \.id) { MenuTaskRow(task: $0, model: model, showsDay: true, close: close) }
                }
            }
            if !today.isEmpty {
                section("Today", count: MenuBarModel.openCount(today)) {
                    ForEach(today, id: \.id) { MenuTaskRow(task: $0, model: model, close: close) }
                }
            }
        }
        .motion(Motion.standard, value: (overdue + today).map(\.id))
    }

    private var upcomingList: some View {
        let days = model.upcomingDays
        return list(empty: days.isEmpty, emptyIcon: "calendar", emptyTitle: "A Quiet Week",
                    emptyText: "Nothing due in the next 7 days.") {
            ForEach(days, id: \.day) { group in
                section(MenuDueDay.name(group.day, today: model.today), detail: MenuDueDay.short(group.day)) {
                    ForEach(group.tasks, id: \.id) { MenuTaskRow(task: $0, model: model, close: close) }
                }
            }
        }
    }

    private var inboxList: some View {
        let items = model.inbox
        return list(empty: items.isEmpty, loaded: model.state.inbox != nil, emptyIcon: "inbox", emptyTitle: "You're All Caught Up",
                    emptyText: "New comments, mentions and assignments show up here.") {
            LazyVStack(spacing: 0) {
                ForEach(items) { MenuInboxRow(item: $0, model: model, close: close) }
            }
            .padding(.top, 4)
            Button("Show All in Taskeni") {
                close()
                MacAppDelegate.shared?.inFrontWindow { $0.go(.inbox) }
            }
            .buttonStyle(.link)
            .font(.callout)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 10)
            .accessibilityIdentifier("menubar.showAllInbox")
        }
    }

    private func list<Rows: View>(empty: Bool, loaded: Bool? = nil, emptyIcon: String, emptyTitle: LocalizedStringKey, emptyText: LocalizedStringKey,
                                  @ViewBuilder rows: () -> Rows) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                if let error = model.error, !model.hasLoaded {
                    Label {
                        Text(error).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Icon("triangle-alert", size: 12, relativeTo: .subheadline)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Palette.danger)
                    .padding(8)
                }
                if empty {
                    if loaded ?? model.hasLoaded {
                        emptyState(icon: emptyIcon, title: emptyTitle, text: emptyText)
                    } else if model.error == nil {
                        ProgressView().controlSize(.small).frame(maxWidth: .infinity).padding(.top, 64)
                            .accessibilityLabel("Loading")
                    }
                } else {
                    rows()
                }
            }
            .padding(.horizontal, 6)
            .padding(.bottom, 8)
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .accessibilityIdentifier("menubar.list")
    }

    private func section<Rows: View>(_ title: String, count: Int? = nil, detail: String? = nil, tint: Color = Palette.secondary,
                                     @ViewBuilder rows: () -> Rows) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 4) {
                Text(title).foregroundStyle(tint)
                if let count, count > 0 { Text("\(count)").monospacedDigit().foregroundStyle(Palette.tertiary) }
                Spacer()
                if let detail { Text(detail).foregroundStyle(Palette.tertiary) }
            }
            .font(.subheadline.weight(.semibold))
            .padding(.horizontal, 8)
            .padding(.top, 10)
            .padding(.bottom, 3)
            .accessibilityElement(children: .combine)
            .accessibilityAddTraits(.isHeader)
            rows()
        }
    }

    private func emptyState(icon: String, title: LocalizedStringKey, text: LocalizedStringKey) -> some View {
        VStack(spacing: 8) {
            Icon(icon, size: 26, relativeTo: .title2)
                .foregroundStyle(Palette.tertiary)
            Text(title).font(.dialogHeading).foregroundStyle(Palette.ink)
            Text(text)
                .font(.callout)
                .foregroundStyle(Palette.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
        }
        .frame(maxWidth: .infinity)
        .padding(.top, 60)
        .padding(.horizontal, 24)
        .accessibilityElement(children: .combine)
    }

    // MARK: signed out

    private var signedOut: some View {
        VStack(spacing: 12) {
            Image("Mark")
                .resizable()
                .renderingMode(.template)
                .frame(width: 40, height: 40)
                .foregroundStyle(Palette.secondary)
                .accessibilityHidden(true)
            Text("Sign In to Taskeni").font(.title3.weight(.semibold)).foregroundStyle(Palette.ink)
            Text("Sign in in the Taskeni window. Your tasks, the timer and quick add then show up here.")
                .font(.callout)
                .foregroundStyle(Palette.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button("Sign In…") { openTaskeni() }
                .buttonStyle(.prominent)
                .controlSize(.large)
                .accessibilityIdentifier("menubar.signIn")
        }
        .padding(32)
    }
}

/// The running timer, ticking, with Stop.
struct MenuTimerCard: View {
    let timer: TimerStore.Running
    let stop: () -> Void

    var body: some View {
        HStack(spacing: 10) {
            Icon("timer", size: 16, relativeTo: .body)
                .foregroundStyle(Palette.highlight)
            VStack(alignment: .leading, spacing: 1) {
                Text(timer.title.isEmpty ? timer.key : timer.title)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1)
                HStack(spacing: 4) {
                    Text(timer.key)
                    Text(verbatim: "·")
                    Text(timerInterval: timer.startedAt...Date.distantFuture, countsDown: false)
                        .monospacedDigit()
                }
                .font(.subheadline)
                .foregroundStyle(Palette.secondary)
            }
            Spacer()
            Button(action: stop) {
                Label("Stop", lucide: "square-stop")
            }
            .controlSize(.small)
            .help("Stop the Timer on \(timer.key)")
            .accessibilityIdentifier("menubar.stopTimer")
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 8)
        .background(Palette.highlightFill, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Timer Running on \(timer.key)")
        .accessibilityIdentifier("menubar.timer")
    }
}
