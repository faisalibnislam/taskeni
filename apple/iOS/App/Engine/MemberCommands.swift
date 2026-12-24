import Foundation
import TaskeniKit

/// People and invitations (controller.jsx `teamVM`, `openInvite`, `addInvite`; features/people/Workload.jsx).
extension Engine {
    nonisolated static func roleLabel(_ role: String) -> String { role.prefix(1).uppercased() + role.dropFirst() }

    nonisolated static func roleTone(_ role: String) -> String {
        ["owner": "orange", "admin": "blue", "member": "gray", "guest": "leaf"][role] ?? "gray"
    }

    /// "8 people · you are the owner. You can change roles and invite people."
    nonisolated static func membersSubtitle(_ s: AppState) -> String {
        let role = T.roleOf(s, s.userId)
        let you = switch role { case "owner": "the owner"; case "admin": "an admin"; default: "a " + role }
        return "\(s.workspace?.strings("memberIds").count ?? 0) people · you are \(you). "
            + (canManageWorkspace(s) ? "You can change roles and invite people." : "Only owners and admins can change roles.")
    }

    func setRole(_ person: String, _ role: String, toasts: Toasts) {
        edit { s in
            guard let ws = s.currentWorkspaceId else { return }
            var roles = s.workspaces[ws]?.doc("roles") ?? [:]
            roles[person] = .string(role)
            s.workspaces[ws]?["roles"] = .object(roles)
        }
        let what = role == "admin" ? "an admin" : role == "guest" ? "a guest" : "a member"
        toasts.push(Toast(tone: .success, title: (state.users[person]?.string("name") ?? "They") + " is now " + what))
    }

    func setJobTitle(_ person: String, _ title: String) {
        edit { s in s.users[person]?["title"] = .string(title.trimmingCharacters(in: .whitespacesAndNewlines)) }
    }

    nonisolated static func dropMember(_ s: inout AppState, workspace ws: String, person: String) {
        guard var w = s.workspaces[ws] else { return }
        w["memberIds"] = .strings(w.strings("memberIds").filter { $0 != person })
        var roles = w.doc("roles")
        roles[person] = nil
        w["roles"] = .object(roles)
        s.workspaces[ws] = w
        for (id, b) in s.boards where b.str("wsId") == ws && b.strings("memberIds").contains(person) {
            s.boards[id]?["memberIds"] = .strings(b.strings("memberIds").filter { $0 != person })
        }
    }

    /// Takes someone out of the open workspace: their boards and assignments go with them.
    func removeMember(_ person: String) {
        edit { s in
            guard let ws = s.currentWorkspaceId else { return }
            Self.dropMember(&s, workspace: ws, person: person)
            for (id, t) in s.tasks where t.strings("assigneeIds").contains(person) {
                s.tasks[id]?["assigneeIds"] = .strings(t.strings("assigneeIds").filter { $0 != person })
            }
        }
    }

    // MARK: invitations

    /// Splits typed addresses and says which aren't addresses. `spaces`: onboarding also splits on spaces.
    nonisolated static func parseEmails(_ text: String, spaces: Bool = false) -> (emails: [String], bad: [String]) {
        let emails = text.split { ",;\n\r".contains($0) || (spaces && $0.isWhitespace) }
            .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }.filter { !$0.isEmpty }
        return (emails, emails.filter { $0.wholeMatch(of: /[^\s@]+@[^\s@]+\.[^\s@]+/) == nil })
    }

    func invite(_ emails: [String], role: String) {
        edit { s in
            guard let ws = s.currentWorkspaceId else { return }
            for e in emails {
                s.invitations.append(["id": .string(UID.make("inv")), "wsId": .string(ws), "email": .string(e), "role": .string(role),
                                      "status": "pending", "invitedBy": .string(s.userId), "sentAt": .nowMs,
                                      "expiresAt": .number(Clock.nowMs + 7 * 86_400_000)])
            }
        }
    }

    private func patchInvitation(_ id: String, _ fields: Doc) {
        edit { s in
            guard let i = s.invitations.firstIndex(where: { $0.id == id && !$0.bool("mine") }) else { return }
            for (k, v) in fields { s.invitations[i][k] = v }
        }
    }

    func resendInvitation(_ id: String) {
        patchInvitation(id, ["status": "pending", "sentAt": .nowMs, "expiresAt": .number(Clock.nowMs + 7 * 86_400_000)])
    }

    func revokeInvitation(_ id: String) { patchInvitation(id, ["status": "revoked"]) }

    /// The invitations of the open workspace (not the ones addressed to me).
    nonisolated static func workspaceInvitations(_ s: AppState) -> [Doc] {
        s.invitations.filter { !$0.bool("mine") && $0.str("wsId") == s.currentWorkspaceId }
    }

    /// Pending invitations for me, to workspaces I'm not in.
    nonisolated static func myInvitations(_ s: AppState) -> [Doc] {
        let email = s.account.string("email").lowercased()
        var seen = Set<String>()
        return s.invitations.filter { i in
            guard i.str("status") == "pending", i.string("email").lowercased() == email, let ws = s.workspaces[i.string("wsId")] else { return false }
            return !ws.strings("memberIds").contains(s.userId) && seen.insert(i.id).inserted
        }
    }

    /// "Expires Dec 31, 2026 · email sent".
    nonisolated static func invitationExpiry(_ i: Doc) -> String {
        let day = { (k: String) in T.fmtLong(T.toISO(Date(timeIntervalSince1970: (i.num(k) ?? 0) / 1000))) }
        switch i.string("status") {
        case "pending":
            let mail: String = switch i.string("emailStatus") {
            case "failed": " · email not delivered" + (i.str("emailError").map { $0.isEmpty ? "" : " (\($0))" } ?? "")
            case "sent": " · email sent"
            case "queued": " · sending email…"
            default: ""
            }
            return "Expires " + day("expiresAt") + mail
        case "expired": return "Expired " + day("expiresAt")
        default: return "Sent " + day("sentAt")
        }
    }

    // MARK: workload

    /// Moves a task from one person to another (a workload chip dropped on someone).
    func reassign(_ taskId: String, from: String, to: String, toasts: Toasts) {
        guard from != to, let t = state.tasks[taskId] else { return }
        let now = t.strings("assigneeIds")
        setAssignees(taskId, now.filter { $0 != from } + (now.contains(to) ? [] : [to]))
        toasts.push(Toast(tone: .success, title: "Assignees updated"))
    }
}

/// `workload` (src/shared/weekly.ts): open tasks per person per week, plus overdue, later and no date.
struct WorkloadTable {
    struct Cell { var tasks: [Doc] = []; var minutes: Double = 0 }
    struct Row: Identifiable {
        let id: String
        var overdue = Cell(), weeks: [Cell], later = Cell(), noDate = Cell(), open = 0
    }

    let weeks: [String]
    let rows: [Row]

    /// The Monday of the week `iso` is in.
    nonisolated static func weekStart(_ iso: String) -> String {
        let d = T.weekday(iso)
        return T.addDays(iso, d == 0 ? -6 : 1 - d)
    }

    init(tasks: [Doc], people: [String], today: String, weeks n: Int = 6) {
        let first = Self.weekStart(today)
        let weeks = (0..<n).map { T.addDays(first, $0 * 7) }
        let end = T.addDays(first, n * 7)
        var rows = people.map { Row(id: $0, weeks: Array(repeating: Cell(), count: n)) }
        let at = Dictionary(people.enumerated().map { ($1, $0) }, uniquingKeysWith: { a, _ in a })
        for t in tasks where !t.bool("done") && !t.bool("archived") {
            let due = t.str("dueDate").flatMap { $0.isEmpty ? nil : $0 }
            let minutes = t.num("estimate") ?? 0
            for person in t.strings("assigneeIds") {
                guard let i = at[person] else { continue }
                rows[i].open += 1
                func add(_ c: inout Cell) { c.tasks.append(t); c.minutes += minutes }
                if let due {
                    if due < today { add(&rows[i].overdue) }
                    else if due >= end { add(&rows[i].later) }
                    else if let w = weeks.lastIndex(where: { $0 <= due }) { add(&rows[i].weeks[w]) }
                    else { add(&rows[i].later) }
                } else { add(&rows[i].noDate) }
            }
        }
        self.weeks = weeks
        self.rows = rows
    }

    nonisolated static func hours(_ m: Double) -> String {
        if m <= 0 { return "" }
        if m < 60 { return "\(Int(m)) min" }
        let h = (m / 60 * 10).rounded() / 10
        return (h == h.rounded() ? "\(Int(h))" : "\(h)") + " h"
    }

    nonisolated static func heavy(_ c: Cell) -> Bool { c.minutes >= 40 * 60 || c.tasks.count >= 12 }
}
