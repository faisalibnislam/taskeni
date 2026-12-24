import SwiftUI

/// One card on Activities (`Row`): who, the task with its key and board, what changed, and the time.
/// A burst opens into its changes; a comment shows its first lines and Reply.
struct ActivityRow: View {
    let row: ActivityModel.Row
    let open: (Doc, String) -> Void
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @State private var expanded = false

    var body: some View {
        let s = engine.state
        let e = row.items[0], t = e.task
        let u = s.users[e.userId]
        HStack(alignment: .top, spacing: 12) {
            TKAvatar(name: u?.string("name") ?? "Someone", src: u?.str("avatar"), color: u?.str("color"), size: .sm).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 4) {
                FlexWrap(spacing: 8, lineSpacing: 2, align: .bottom) {
                    Text(t.string("title")).workFont(.control(13), line: 1.35).foregroundStyle(TK.textPrimary).lineLimit(1)
                        .frame(minWidth: 200, alignment: .leading)
                        .opensForVoiceOver { open(t, e.focus) }
                    Text(WorkText.join([WorkText.keyOrParent(s, t), s.boards[t.string("boardId")]?.string("name")])).workFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1)
                }
                FlexWrap(spacing: 8) {
                    Text(u?.string("name") ?? "Someone").workFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                    if row.items.count > 1 {
                        Button { withAnimation(TKMotion.fast) { expanded.toggle() } } label: {
                            HStack(spacing: 4) { Text("made \(row.items.count) changes"); TKIcon(expanded ? "chevron-up" : "chevron-down", size: 13) }
                                .workControl(.bodySm).foregroundStyle(TK.textSecondary).contentShape(.rect)
                        }
                        .buttonStyle(.plain).tkHitSlop().accessibilityValue(Text(expanded ? "Expanded" : "Collapsed"))
                    } else { ActivityChange(change: e.change) }
                }
                if expanded, row.items.count > 1 { burst(t) }
                if e.kind == "comment" { comment(e) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            Text(ActivityModel.time(e.at)).workFont(.meta).foregroundStyle(TK.textTertiary).fixedSize()
        }
        .padding(.vertical, 13).padding(.horizontal, 17)
        .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(router.current == .task(t.id) ? TK.textPrimary : TK.borderSubtle, lineWidth: 1))
        .contentShape(.rect(cornerRadius: 8))
        .onTapGesture { open(t, e.focus) }
        .modifier(MenuIfHeld(id: t.id))
        .accessibilityElement(children: .contain)
        .accessibilityAction(named: Text("Open the task")) { open(t, e.focus) }
    }

    private func burst(_ t: Doc) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            ForEach(row.items) { x in
                HStack(spacing: 8) {
                    Text(ActivityModel.time(x.at)).workFont(.meta).foregroundStyle(TK.textTertiary).frame(minWidth: 62, alignment: .leading)
                    ActivityChange(change: x.change)
                }
                .contentShape(.rect).onTapGesture { open(t, x.focus) }
            }
        }
        .padding(.leading, 14).padding(.top, 2)
        .overlay(alignment: .leading) { Rectangle().fill(TK.borderSubtle).frame(width: 2) }
    }

    private func comment(_ e: ActivityModel.Entry) -> some View {
        HStack(alignment: .bottom, spacing: 12) {
            Text(e.body).workFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(2).fixedSize(horizontal: false, vertical: true)
                .padding(.vertical, 8).padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading)
                .background(TK.surfacePage, in: .rect(cornerRadius: 5))
            TKButton("Reply", icon: "message-square", variant: .subtle, size: .sm) { open(e.task, "comment") }.fixedSize()
        }
    }
}

/// The task's long-press menu, for tasks the app holds.
private struct MenuIfHeld: ViewModifier {
    let id: String
    @Environment(Engine.self) private var engine
    func body(content: Content) -> some View { if engine.state.tasks[id] != nil { content.workTaskMenu(id) } else { content } }
}

/// What changed, in words and chips (`Change`): "Requests → In progress", "Finished", "Due Nov 8".
struct ActivityChange: View {
    let change: ActivityModel.Change

    var body: some View {
        Group {
            switch change.kind {
            case "comment": Text("commented")
            case "moved":
                FlexWrap(spacing: 4) {
                    if let l = change.label { Text(l) }
                    if let from = change.from { chip(from); TKIcon("arrow-right", size: 12).foregroundStyle(TK.textTertiary) }
                    if let to = change.to { chip(to) }
                }
                .fixedSize(horizontal: change.from == nil, vertical: false)
            case "done": Text("Finished").workControl(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textSuccess)
            case "due":
                if let due = change.due { HStack(spacing: 4) { Text("Due"); chip(due) } } else { Text(change.label ?? "") }
            default: Text(change.label ?? "")
            }
        }
        .workControl(.bodySm).foregroundStyle(TK.textSecondary)
    }

    private func chip(_ text: String) -> some View {
        Text(text).workFont(.labelSm).foregroundStyle(TK.textPrimary).lineLimit(1)
            .padding(.vertical, 1).padding(.horizontal, 8).background(TK.surfaceMuted, in: .rect(cornerRadius: 3))
            .frame(maxWidth: 180, alignment: .leading).fixedSize(horizontal: false, vertical: true)
    }
}
