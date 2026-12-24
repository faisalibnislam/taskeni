#if DEBUG
import Foundation
import TaskeniKit

/// Debug builds only: `-show <state>` opens something on the first task, on Quick add or in Keni AI,
/// so screenshots can check states that need a tap ("repeats", "due", "scroll:time", "keni:answer"…).
@MainActor
enum TaskLaunch {
    private static var used = false

    static let state: String? = {
        let a = ProcessInfo.processInfo.arguments
        guard let i = a.firstIndex(of: "-show"), a.indices.contains(i + 1) else { return nil }
        return a[i + 1]
    }()

    static func apply(to page: TaskPage) {
        guard !used, let state else { return }
        used = true
        if ProcessInfo.processInfo.arguments.contains("-dark") { page.engine.edit { $0.prefs["theme"] = "dark" } }
        Task {
            try? await Task.sleep(for: .milliseconds(900))
            switch state {
            case "repeats": page.sheet = .repeats(nil)
            case "series":
                page.edit { TaskRecurrence.save(&$0, page.id, rule: TaskRecurrence.defaultRule(for: page.task ?? [:])) }
            case "series-dialog":
                page.edit { TaskRecurrence.save(&$0, page.id, rule: TaskRecurrence.defaultRule(for: page.task ?? [:])) }
                page.sheet = .repeats(nil)
            case "scope": page.sheet = .scope(patch: ["priority": "low"], label: "set the priority to Low")
            case "move": page.sheet = .work(.move)
            case "place": page.sheet = .work(.place)
            case "snooze": page.sheet = .work(.snooze)
            case "log": page.sheet = .logTime
            case "estimate": page.sheet = .estimate
            case "board-labels": page.sheet = .labels
            case "completion": page.sheet = .completion
            case "assignees": page.popover = .assignees
            case "labels": page.popover = .labels
            case "start": page.popover = .start
            case "due": page.popover = .due
            case "title": page.editingTitle = page.task?.string("title")
            case "activity", "files": page.tab = state
            case "delete": page.askDelete()
            case "timer": page.toggleTimer(); page.focus = "s-time"
            case "done": page.toggleDone(page.id)
            case "checklist":
                page.edit { TaskOps.addSteps(&$0, page.id, ["Write the draft", "Ask Priya to review it"], asSubtasks: false) }
                page.focus = "s-checklists"
            case "attachments", "preview":
                let me = page.state.userId, at = JSONValue.nowMs
                let files: [Doc] = [("f1", "Dana.jpg", "image/jpeg", 48_213, "/brand/people/dana.jpg"), ("f2", "Notes.md", "text/markdown", 812, "/robots.txt"), ("f3", "Plan.sketch", "", 2_400_000, "/x")].map { f -> Doc in
                    ["id": .string(f.0), "name": .string(f.1), "mime": .string(f.2), "size": .num(f.3), "url": .string(f.4), "uploaderId": .string(me), "uploadedAt": at, "storageId": .string(f.0)]
                }
                page.edit {
                    TaskOps.patch(&$0, page.id, ["attachments": .docs(files), "coverAttachmentId": "f1"])
                    _ = TaskOps.addPin(&$0, page.id, attachment: "f1", x: 0.4, y: 0.35, "Crop a little tighter here")
                }
                if state == "preview" { page.cover = .preview("f1") } else { page.focus = "s-files" }
            case "mention":
                page.commentCaret = 10
                page.comment = "Thanks @pr"
                page.commentFocused = true
            case "keni", "keni:busy", "keni:error", "keni:off", "keni:used": page.router.keniOpen = true; KeniSession.of(page.engine).seed(state)
            case "keni:answer": KeniSession.of(page.engine).seed(state); page.router.keniOpen = true
            default:
                if state.hasPrefix("land:") { page.land(on: String(state.dropFirst(5))); return }
                if state.hasPrefix("quick:") { page.router.quickAdd(); return }
                if state.hasPrefix("scroll:") { page.focus = String(state.dropFirst(7)) }
            }
        }
    }
}

extension KeniSession {
    /// Sample conversations for the states a server would give.
    func seed(_ state: String) {
        switch state {
        case "keni:answer":
            let day = 86_400_000.0
            let lines: [Doc] = [
                ["type": "move", "taskId": "t_show_0_0", "listId": .from(engine.state.boards["b_show_0"]?.strings("listOrder").first), "line": "Move TSK-270 to Ideas"],
                ["type": "create_label", "boardId": "b_show_0", "name": "Press", "newId": "new:lb1", "line": "Create the label Press on Content calendar"],
                ["type": "label", "taskId": "t_show_0_0", "labelId": "new:lb1", "deps": [1], "line": "Label TSK-270 Press"],
                ["type": "invite", "email": "sam@example.com", "role": "member", "undoable": false, "warn": "An invitation email goes out. Undo doesn’t cover this.", "line": "Invite sam@example.com as a member"],
            ]
            messages = [
                Message(["id": "m1", "role": "user", "text": "What’s overdue for me this week?", "createdAt": .number(Clock.nowMs - day)]),
                Message(["id": "m2", "role": "assistant", "text": "Two tasks are overdue: TSK-270 (Pricing page FAQ) and TSK-271.\n\n- **TSK-270** was due yesterday\n- TSK-271 is waiting on review", "createdAt": .number(Clock.nowMs - day + 9000), "credits": 1.42]),
                Message(["id": "m3", "role": "user", "text": "Move the FAQ back to Ideas, label it Press and invite Sam", "createdAt": .number(Clock.nowMs - 60_000)]),
                Message(["id": "m4", "role": "assistant", "text": "Here’s what I’d change.", "createdAt": .number(Clock.nowMs - 50_000), "changes": .docs(lines.map { var d = $0; d["state"] = "proposed"; return d }),
                         "dropped": ["Couldn’t find a board called “Press kit”."], "credits": 2.1, "note": "Keni AI looked at the 400 open tasks due soonest (of 512)."]),
            ]
        case "keni:error": Task { try? await Task.sleep(for: .seconds(1)); ask("What’s overdue for me this week?") }
        case "keni:off", "keni:used":
            Task {
                try? await Task.sleep(for: .seconds(1))
                var s = KeniStatus.demo
                if state == "keni:off" { s.enabled = false } else { s.exhausted = true }
                status = s
            }
        default: break
        }
    }
}
#endif
