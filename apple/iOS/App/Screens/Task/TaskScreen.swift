import SwiftUI
import TaskeniKit

/// An open task (generated/TaskOpen.jsx, controller `taskVM`): the web's white sheet, full screen on
/// phones and in the shell's centred panel on wider screens. Header, title, properties, then
/// Overview, Activity and Files.
struct TaskScreen: View {
    let taskId: String
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @State private var page: TaskPage?

    var body: some View {
        Group {
            if let page { TaskBody(page: page) } else { TK.surfaceDefault }
        }
        .background(TK.surfaceDefault.ignoresSafeArea())
        .onAppear {
            guard page == nil else { return }
            let p = TaskPage(id: taskId, engine: engine, router: router, toasts: toasts)
            page = p
            engine.workRemember("task", taskId)
            // What a notification or a search hit came for.
            if let spot = WorkUI.shared.takeFocus(taskId) { p.land(on: spot) }
            #if DEBUG
            TaskLaunch.apply(to: p)
            #endif
        }
        // Remember when I last looked, for "Catch me up".
        .onDisappear { engine.markTaskSeen(taskId) }
    }
}

private struct TaskBody: View {
    @Bindable var page: TaskPage
    @State private var menus = WorkMenuState()

    var body: some View {
        let s = page.state
        VStack(spacing: 0) {
            if let t = s.tasks[page.id] {
                TaskHeader(page: page, t: t, s: s)
                content(t, s)
            } else {
                HStack { Spacer(); TKIconButton("x", label: "Close", size: .sm, action: page.close) }.padding(.horizontal, 18).padding(.vertical, 12)
                TKEmptyState(icon: "triangle-alert", title: "This task was deleted", description: "It is no longer on this board. Anything you had open here is gone.", big: true,
                             action: ("Back to the board", page.close))
                Spacer()
            }
        }
        .sheet(item: $page.sheet) { TaskSheetView(page: page, sheet: $0) }
        .tkConfirm($page.confirm)
        // Long-pressing a subtask or a linked task: the same menu as everywhere else.
        .workMenus(menus)
        .fullScreenCover(item: $page.cover) { cover in
            switch cover {
            case .preview(let id): TaskPreview(page: page, fileId: id)
            case .camera:
                TaskCamera { image in
                    let name = TaskUploads.screenshotName().replacingOccurrences(of: "Screenshot", with: "Photo").replacingOccurrences(of: ".png", with: ".jpg")
                    TaskUploads.shared.add(image, to: page.id, name: name, engine: page.engine, toasts: page.toasts)
                }
                .ignoresSafeArea()
            }
        }
        .onChange(of: TaskPage.watched(s.tasks[page.id])) { old, new in page.changed(from: old, to: new) }
    }

    private func content(_ t: Doc, _ s: AppState) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                VStack(alignment: .leading, spacing: 24) {
                    heading(t, s)
                    if let series = TaskRecurrence.series(s, of: t) { occurrence(t, series) }
                    TaskProperties(page: page, t: t, s: s)
                    TaskActions(page: page, t: t, s: s)
                    TKTabs(items: [("overview", "Overview", nil), ("activity", "Activity", (s.activity[t.id] ?? []).count), ("files", "Files", TaskFile.all(t).count)], selection: $page.tab)
                    switch page.tab {
                    case "activity": TaskActivity(page: page, t: t, s: s)
                    case "files": TaskFiles(page: page, t: t, s: s, full: false)
                    default:
                        VStack(alignment: .leading, spacing: 32) {
                            TaskExtras(page: page, t: t, s: s)
                            TaskDescription(page: page, t: t)
                            TaskSubtasks(page: page, t: t, s: s).id("s-subtasks")
                            TaskDependencies(page: page, t: t, s: s).id("s-dependencies")
                            TaskTime(page: page, t: t, s: s).id("s-time")
                            TaskChecklists(page: page, t: t).id("s-checklists")
                            TaskFiles(page: page, t: t, s: s).id("s-files")
                            TaskComments(page: page, t: t, s: s)
                        }
                    }
                }
                .padding(.horizontal, 24).padding(.vertical, 20)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: page.focus, initial: true) { _, f in
                guard let f else { return }
                Task { try? await Task.sleep(for: .milliseconds(250)); withAnimation(TKMotion.normal) { proxy.scrollTo(f, anchor: f.hasPrefix("s-") ? .top : .center) } }
            }
            .onChange(of: page.commentFocused) { _, on in
                guard on else { return }
                Task { try? await Task.sleep(for: .milliseconds(350)); withAnimation(TKMotion.normal) { proxy.scrollTo("composer", anchor: .bottom) } }
            }
        }
    }

    // MARK: title

    private func heading(_ t: Doc, _ s: AppState) -> some View {
        let creator = s.users[t.string("createdBy")], name = creator?.string("name") ?? "Someone"
        let made = T.fmtLong(T.toISO(Date(timeIntervalSince1970: (t.num("createdAt") ?? 0) / 1000)))
        return VStack(alignment: .leading, spacing: 12) {
            if page.editingTitle != nil { TaskTitleEditor(page: page) } else {
                Button { page.editingTitle = t.string("title") } label: {
                    Text(t.string("title")).tkFont(.h2).foregroundStyle(TK.textPrimary).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading).contentShape(.rect)
                }
                .buttonStyle(.plain)
                .accessibilityAddTraits(.isHeader).accessibilityHint(Text("Edits the title"))
            }
            HStack(alignment: .top, spacing: 8) {
                TKAvatar(name: name, src: creator?.str("avatar"), color: creator?.str("color"), size: .xs).accessibilityHidden(true)
                Text("\(name) created this on \(made) · updated \(T.relTime(t.num("updatedAt") ?? Clock.nowMs))").tkFont(.meta).foregroundStyle(TK.textTertiary)
                    .fixedSize(horizontal: false, vertical: true).padding(.top, 2)
            }
            .accessibilityElement(children: .combine)
        }
    }

    private func occurrence(_ t: Doc, _ series: Doc) -> some View {
        let note = (series.bool("paused") ? "Paused series · " : "") + TaskRecurrence.summary(series.doc("rule"))
            + (t.str("occurrenceDate").map { " · this occurrence is " + T.fmtLong($0) } ?? "") + ". Completing, rescheduling, or deleting this one does not change the rest."
        return FlowRow(spacing: 12) {
            HStack(alignment: .top, spacing: 12) {
                TKIcon("repeat", size: 15).foregroundStyle(TK.textInfo).padding(.top, 2)
                Text(note).tkFont(.bodySm).foregroundStyle(TK.textPrimary).fixedSize(horizontal: false, vertical: true)
            }
            TKButton("Edit schedule", icon: "repeat", size: .sm) { page.show(.repeats(nil)) }
        }
        .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, alignment: .leading)
        .background(TK.surfaceInfoSubtle, in: .rect(cornerRadius: 5))
        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
    }
}

private struct TaskTitleEditor: View {
    @Bindable var page: TaskPage
    @State private var focused = true

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            TaskTextArea(placeholder: "Task title", text: Binding { page.editingTitle ?? "" } set: { page.editingTitle = $0.replacingOccurrences(of: "\n", with: " ") },
                         focused: $focused, rows: 2, accessibility: "Task title", onSubmit: page.saveTitle)
            HStack(spacing: 8) {
                TKButton("Save title", variant: .primary, size: .sm, action: page.saveTitle)
                TKButton("Cancel", variant: .subtle, size: .sm) { page.editingTitle = nil }
            }
        }
    }
}

/// Mark complete, Copy link, votes, and when it was saved.
private struct TaskActions: View {
    let page: TaskPage
    let t: Doc
    let s: AppState

    var body: some View {
        let b = page.board, done = t.bool("done")
        let to = b.str("completionListId").flatMap { $0 == t.str("listId") ? nil : s.lists[$0]?.string("name") }
        TaskSpringRow {
            TKButton(done ? "Reopen task" : to.map { "Mark complete and move to " + $0 } ?? "Mark complete", icon: "circle-check", variant: done ? .secondary : .primary) { page.toggleDone(t.id) }
            TKButton("Copy link", icon: "link", action: { page.engine.workCopyLink(t.id, toasts: page.toasts) })
            if b.bool("votes") {
                let mine = s.votes[t.id]?.strings("ids").contains(s.userId) ?? false, n = TaskOps.voteCount(s, t.id)
                TKButton((mine ? "Voted" : "Vote") + (n > 0 ? " · \(n)" : ""), icon: "thumbs-up", variant: mine ? .primary : .secondary) { page.edit { TaskOps.toggleVote(&$0, t.id) } }
                    .accessibilityLabel(Text((mine ? "Remove your vote" : "Vote for this") + (n > 0 ? " (\(n) \(n == 1 ? "vote" : "votes"))" : "")))
                if n > 0 { Text(TaskOps.voters(s, t.id)).tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1).frame(maxWidth: 240) }
            }
            TaskSpring()
            Text("Saved " + T.relTime(t.num("updatedAt") ?? Clock.nowMs)).tkFont(.meta).foregroundStyle(TK.textTertiary)
        }
    }
}

/// The header row: where the task is (each part opens or copies), copy link, "…" and ×.
private struct TaskHeader: View {
    let page: TaskPage
    let t: Doc
    let s: AppState

    var body: some View {
        HStack(spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                if let p = TaskOps.parent(s, t), !p.bool("archived") {
                    Button { page.open(p) } label: {
                        HStack(spacing: 4) {
                            TKIcon("arrow-left", size: 13).foregroundStyle(TK.textSecondary)
                            Text(p.string("title").isEmpty ? "Untitled task" : p.string("title")).foregroundStyle(TK.textPrimary).lineLimit(1)
                        }
                        .padding(.horizontal, 8).frame(minHeight: 24)
                        .background(TK.surfaceSubtle, in: .rect(cornerRadius: 4))
                        .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TK.borderSubtle, lineWidth: 1))
                    }
                    .buttonStyle(.plain).tkHitSlop().padding(.leading, -8)
                    .accessibilityLabel(Text("Back to " + p.string("title")))
                }
                crumb
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            HStack(spacing: 8) {
                TKIconButton("link", label: "Copy link", size: .sm, action: { page.engine.workCopyLink(t.id, toasts: page.toasts) })
                Menu { TaskPageMenu(page: page, t: t, s: s) } label: {
                    TKIcon("ellipsis", size: 14).foregroundStyle(TK.textTertiary).frame(width: 28, height: 28).contentShape(.rect)
                }
                .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text("Task actions"))
                TKIconButton("x", label: "Close", size: .sm, action: page.close).padding(.leading, -4)
            }
        }
        .tkFont(.meta)
        .padding(.vertical, 12).padding(.leading, 22).padding(.trailing, 18)
        .overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
    }

    @ViewBuilder private var crumb: some View {
        // With a home board private to me, the crumb names where I see the task.
        let home = page.board, stub = home.isEmpty || home.bool("stub")
        let seen = stub ? TaskOps.placements(s, of: t.id).first : nil
        let b = seen.flatMap { s.boards[$0.string("boardId")] } ?? home
        let list = s.lists[seen?.string("listId") ?? t.string("listId")]?.string("name")
        HStack(spacing: 4) {
            if stub && seen == nil { Text("From a private board") } else {
                Button { page.openBoard(b.id) } label: { HStack(spacing: 8) { TKBoardIcon(board: b, size: .xs); Text(b.string("name")).lineLimit(1) } }
                    .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text("Open " + b.string("name")))
                Text("·")
                Text(list ?? "No list").lineLimit(1)
            }
            if TaskOps.parent(s, t) == nil, !t.string("key").isEmpty {
                Text("·")
                Button { page.copy(t.string("key"), "Copied " + t.string("key"), tone: .success) } label: { Text(t.string("key")).fixedSize() }
                    .buttonStyle(.plain).tkHitSlop().accessibilityLabel(Text("Copy " + t.string("key")))
            }
        }
        .foregroundStyle(TK.textTertiary)
    }
}

/// The "…" menu (controller `taskMenu`).
private struct TaskPageMenu: View {
    let page: TaskPage
    let t: Doc
    let s: AppState

    var body: some View {
        let hidden = t.bool("homeHidden") || page.board.bool("stub")
        if !hidden {
            Section("Move to") {
                ForEach(page.board.strings("listOrder").compactMap { s.lists[$0] }.filter { !$0.bool("archived") }, id: \.id) { l in
                    let here = l.id == t.str("listId")
                    Button { page.move(to: l.id) } label: { Label(l.string("name"), systemImage: here ? "checkmark" : "arrow.right") }.disabled(here)
                }
                Button("Move or copy to another board…", systemImage: "rectangle.split.3x1") { page.show(.work(.move)) }
                if page.engine.workCanPlace, TaskOps.parent(s, t) == nil { Button("Also show on…", systemImage: "plus.square.on.square") { page.show(.work(.place)) } }
            }
        }
        Section {
            Button(t.bool("done") ? "Mark incomplete" : "Mark complete", systemImage: "checkmark.circle") { page.toggleDone(t.id) }
            if WorkSnooze.isSnoozed(t, T.todayISO()) {
                Button("Unsnooze (until \(T.fmtShort(t.str("snoozedUntil"))))", systemImage: "moon") { page.engine.workSnooze([t.id], nil, toasts: page.toasts) }
            } else {
                Button("Snooze until…", systemImage: "moon") { page.show(.work(.snooze)) }
            }
            Button("Duplicate", systemImage: "doc.on.doc") { page.engine.workDuplicate(t.id, toasts: page.toasts) }
            if !hidden { Button("Save as template", systemImage: "square.grid.2x2") { page.engine.workSaveTemplate(t.id, toasts: page.toasts) } }
            Button("Copy link", systemImage: "link", action: { page.engine.workCopyLink(t.id, toasts: page.toasts) })
            Button("Copy as brief", systemImage: "doc.on.clipboard") { page.engine.workCopyBrief(t.id, toasts: page.toasts) }
        }
        if !hidden {
            Section {
                Button("Archive", systemImage: "archivebox", action: page.archive)
                Button("Delete", systemImage: "trash", role: .destructive, action: page.askDelete)
            }
        }
    }
}
