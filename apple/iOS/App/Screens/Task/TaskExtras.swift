import SwiftUI
import TaskeniKit

/// The top of the Overview tab (features/task/TaskExtras.jsx, AlsoOn.jsx): a teammate's update,
/// who's here, the boards it shows on, pull requests, and Keni AI's helpers.
struct TaskExtras: View {
    let page: TaskPage
    let t: Doc
    let s: AppState

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let who = page.remoteNote {
                HStack(spacing: 12) {
                    TKIcon("info", size: 15).foregroundStyle(TK.textSecondary)
                    Text("\(who) just updated this task. You’re seeing the latest version.").tkFont(.bodySm).foregroundStyle(TK.textPrimary)
                        .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                    TKButton("OK", variant: .subtle, size: .sm) { page.remoteNote = nil }
                }
                .padding(.horizontal, 12).padding(.vertical, 8)
                .background(TK.surfaceInfoSubtle, in: .rect(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
            }
            TaskPresence(id: t.id)
            alsoOn
            pullRequests
            TaskKeniHelpers(page: page)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: shows on

    @ViewBuilder private var alsoOn: some View {
        let placed = TaskOps.placements(s, of: t.id).filter { s.boards[$0.string("boardId")].map { !$0.bool("archived") } ?? false }
        let canAdd = page.engine.workCanPlace && !t.bool("homeHidden") && TaskOps.parent(s, t) == nil
        if !placed.isEmpty || canAdd {
            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 8) {
                    Text("Shows on").tkFont(.label).foregroundStyle(TK.textSecondary).accessibilityAddTraits(.isHeader)
                    Spacer(minLength: 0)
                    if canAdd { TKButton("Also show on…", icon: "copy-plus", variant: .subtle, size: .sm) { page.show(.work(.place)) } }
                }
                let home = page.board
                if home.isEmpty || home.bool("stub") {
                    boardRow("lock", "From a private board", nil)
                } else {
                    boardRow("house", home.string("name"), s.lists[t.string("listId")]?.string("name")) { page.openBoard(home.id) }
                }
                ForEach(placed, id: \.id) { p in
                    let b = s.boards[p.string("boardId")] ?? [:]
                    HStack(spacing: 8) {
                        boardRow("columns-3", b.string("name"), s.lists[p.string("listId")]?.string("name")) { page.openBoard(b.id) }
                        if T.roleOf(s, s.userId) != "guest" { TKIconButton("x", label: "Remove from " + b.string("name"), size: .sm) { page.unplace(p) } }
                    }
                }
            }
        }
    }

    private func boardRow(_ icon: String, _ board: String, _ list: String?, open: (() -> Void)? = nil) -> some View {
        Button { open?() } label: {
            HStack(spacing: 8) {
                TKIcon(icon, size: 15).foregroundStyle(TK.textTertiary)
                HStack(spacing: 4) {
                    Text(board).tkFont(TKType.bodySm.with(weight: open == nil ? .regular : .medium)).foregroundStyle(open == nil ? TK.textSecondary : TK.textPrimary)
                    if let list { Text("· " + list).tkFont(.bodySm).foregroundStyle(TK.textSecondary).layoutPriority(1) }
                }
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .frame(minHeight: 32).contentShape(.rect)
        }
        .buttonStyle(.plain).allowsHitTesting(open != nil)
        .accessibilityLabel(Text(open == nil ? board : "Open \(board)" + (list.map { ", \($0)" } ?? "")))
    }

    // MARK: pull requests

    @ViewBuilder private var pullRequests: some View {
        let prs = t.docs("prs")
        if !prs.isEmpty {
            VStack(alignment: .leading, spacing: 8) {
                Text("Pull requests").tkFont(.label).foregroundStyle(TK.textSecondary)
                ForEach(Array(prs.enumerated()), id: \.offset) { _, p in
                    let state = p.string("state")
                    Button { if let u = TaskMarkdown.safeHref(p.string("url")).flatMap(URL.init(string:)) { UIApplication.shared.open(u) } } label: {
                        HStack(spacing: 8) {
                            TKIcon("git-pull-request", size: 15).foregroundStyle(TK.textTertiary)
                            Text(p.string("title")).tkFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            Text("\(p.string("repo"))#\(p.int("number") ?? 0)").tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1)
                            TKTag(text: state, tone: ["merged": "lavender", "open": "teal"][state] ?? "gray", size: .sm)
                        }
                        .padding(.horizontal, 12).padding(.vertical, 8).frame(minHeight: 36)
                        .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
                        .contentShape(.rect)
                    }
                    .buttonStyle(.plain).tkHitSlop()
                }
            }
        }
    }
}

/// Who else has the task open right now (features/Presence.jsx): a heartbeat every 10 s.
private struct TaskPresence: View {
    let id: String
    @Environment(Engine.self) private var engine
    @State private var here: [String] = []
    @State private var token: String?

    var body: some View {
        let people = here.filter { $0 != engine.state.userId }.compactMap { engine.state.users[$0] }
        Group {
            if !people.isEmpty {
                HStack(spacing: 8) {
                    Circle().fill(TK.stateSuccess).frame(width: 7, height: 7)
                    TKAvatarGroup(people: people.map { ($0.string("name"), $0.str("avatar"), $0.str("color")) }, max: 3, size: .sm)
                }
                .accessibilityElement(children: .ignore).accessibilityLabel(Text(label(people)))
            } else { Color.clear.frame(height: 0).accessibilityHidden(true) }
        }
        .task(id: id) { await beat() }
        .task(id: token) {
            guard let token else { return }
            for await rows in engine.watch("presence:list", ["roomToken": .string(token)]) {
                here = rows.array.filter { $0["online"].bool == true }.compactMap { $0["userId"].string }
            }
        }
    }

    private func label(_ people: [Doc]) -> String {
        let n = people.map { $0.string("name").split(separator: " ").first.map(String.init) ?? "Someone" }
        let who = n.count > 2 ? n.prefix(2).joined(separator: ", ") + " and \(n.count - 2) more" : n.joined(separator: " and ")
        return who + (n.count == 1 ? " is" : " are") + " here now"
    }

    private func beat() async {
        guard !engine.isDemo else { return }
        let session = UUID().uuidString
        var bye: String?
        while !Task.isCancelled {
            // Being seen is a nicety: a missed beat just drops me from the list until the next one.
            if let r = try? await engine.mutation("presence:heartbeat", ["roomId": .string("task:" + id), "userId": .string(engine.state.userId),
                                                                          "sessionId": .string(session), "interval": 10_000]) {
                bye = r["sessionToken"].string
                if token != r["roomToken"].string { token = r["roomToken"].string }
            }
            try? await Task.sleep(for: .seconds(10))
        }
        if let bye { Task { [engine] in _ = try? await engine.mutation("presence:disconnect", ["sessionToken": .string(bye)]) } }
    }
}

/// "Catch me up" and "Suggest steps", when Keni AI is on for the workspace.
private struct TaskKeniHelpers: View {
    let page: TaskPage
    @State private var status: KeniStatus?
    @State private var busy: String?
    @State private var summary: Summary?
    @State private var steps: [Step]?

    private struct Summary { var points: [(text: String, refs: [String])]; var new: Int }
    private struct Step: Identifiable { let id = UUID(); var text: String; var on = true }

    var body: some View {
        Group {
            if let status, status.configured, status.enabled {
                VStack(alignment: .leading, spacing: 12) {
                    FlowRow(spacing: 8) {
                        TKButton(busy == "catchup" ? "Keni AI is reading…" : "Catch me up", icon: "keni-ai", variant: .keni, size: .sm, action: catchUp).disabled(busy != nil)
                        TKButton(busy == "steps" ? "Keni AI is thinking…" : "Suggest steps", icon: "keni-ai", variant: .keni, size: .sm, action: suggest).disabled(busy != nil)
                    }
                    if let summary { panel { summaryView(summary) } }
                    if steps != nil { panel { stepsView } }
                }
            } else {
                Color.clear.frame(height: 0).accessibilityHidden(true)
            }
        }
        // When the status can't be read (offline), the helpers stay hidden: they couldn't run either.
        .task(id: page.state.currentWorkspaceId) { status = try? await page.engine.keniStatus() }
    }

    private func panel<C: View>(@ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 0, content: content)
            .padding(12).frame(maxWidth: .infinity, alignment: .leading)
            .background(TK.surfaceSubtle, in: .rect(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
    }

    @ViewBuilder private func summaryView(_ s: Summary) -> some View {
        HStack(spacing: 8) {
            Text(s.new > 0 ? "Since you last looked (\(s.new) updates)" : "Where this stands").tkFont(.label).foregroundStyle(TK.textSecondary)
            Spacer(minLength: 0)
            TKIconButton("x", label: "Close summary", size: .sm) { summary = nil }
        }
        .padding(.bottom, 8)
        if s.points.isEmpty { Text("Nothing new to summarise.").tkFont(.bodySm).foregroundStyle(TK.textSecondary) }
        VStack(alignment: .leading, spacing: 4) {
            ForEach(Array(s.points.enumerated()), id: \.offset) { _, p in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•").tkFont(.bodySm)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(p.text).tkFont(.bodySm).fixedSize(horizontal: false, vertical: true)
                        HStack(spacing: 12) {
                            ForEach(Array(p.refs.prefix(3).enumerated()), id: \.offset) { j, r in
                                Button("[\(j + 1)]") { jump(r) }.tkFont(.meta).underline().foregroundStyle(TK.textTertiary).buttonStyle(.plain).tkHitSlop()
                                    .accessibilityLabel(Text("Show source \(j + 1)"))
                            }
                        }
                    }
                }
                .foregroundStyle(TK.textPrimary)
            }
        }
        Text("Keni AI summary. Each point links to the comment or change it came from.").tkFont(.meta).foregroundStyle(TK.textTertiary).padding(.top, 8)
    }

    @ViewBuilder private var stepsView: some View {
        Text("Suggested steps. Edit or untick them, then add.").tkFont(.label).foregroundStyle(TK.textSecondary).padding(.bottom, 8)
        VStack(spacing: 8) {
            ForEach(Binding { steps ?? [] } set: { steps = $0 }) { $st in
                HStack(spacing: 8) {
                    TKCheckbox(checked: st.on, label: st.text) { st.on.toggle() }
                    TextField("Step", text: $st.text, axis: .vertical).tkFont(TKType.bodySm.with(size: 16)).foregroundStyle(TK.textPrimary)
                        .padding(.vertical, 4).overlay(alignment: .bottom) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                }
                .frame(minHeight: 36)
            }
        }
        FlowRow(spacing: 8) {
            TKButton("Add to checklist", variant: .primary, size: .sm) { add(false) }
            TKButton("Add as subtasks", size: .sm) { add(true) }
            TKButton("Discard", variant: .subtle, size: .sm) { steps = nil }
        }
        .padding(.top, 12)
    }

    private func jump(_ ref: String) {
        if (page.state.comments[page.id] ?? []).contains(where: { $0.id == ref }) { page.focus = "c-" + ref } else { page.tab = "activity"; page.focus = "a-" + ref }
    }

    private func catchUp() {
        guard let ws = page.state.currentWorkspaceId else { return }
        busy = "catchup"
        let since = page.state.prefs.doc("seen").num(page.id) ?? Clock.nowMs - 7 * 86_400_000
        Task {
            defer { busy = nil }
            do {
                let r = try await KeniMotion.shared.run { try await page.engine.taskAction("ai:catchUpTask", ["wsId": .string(ws), "taskId": .string(page.id), "since": .number(since)]) }
                summary = Summary(points: r["points"].array.map { ($0["text"].string ?? "", $0["refs"].array.compactMap(\.string)) }, new: r["newCount"].int ?? 0)
            } catch { page.fail("Couldn't summarise", error) }
        }
    }

    private func suggest() {
        guard let ws = page.state.currentWorkspaceId else { return }
        busy = "steps"
        Task {
            defer { busy = nil }
            do {
                let r = try await KeniMotion.shared.run { try await page.engine.taskAction("ai:breakdown", ["wsId": .string(ws), "taskId": .string(page.id)]) }
                steps = r["steps"].array.compactMap(\.string).map { Step(text: $0) }
            } catch { page.fail("Couldn't suggest steps", error) }
        }
    }

    private func add(_ asSubtasks: Bool) {
        let chosen = (steps ?? []).filter(\.on).map { $0.text.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        guard !chosen.isEmpty else { return }
        page.engine.finish("\(chosen.count) " + (asSubtasks ? "subtasks added" : "checklist items added"), toasts: page.toasts) {
            TaskOps.addSteps(&$0, page.id, chosen, asSubtasks: asSubtasks)
        }
        steps = nil
    }
}
