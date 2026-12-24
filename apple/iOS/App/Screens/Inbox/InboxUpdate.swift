import SwiftUI

/// One update on an inbox card (`Update`): who, what, when, the unread dot, and the comment under it
/// with Like. `compact` is Home's preview.
struct InboxUpdate: View {
    let n: Doc
    let task: Doc?
    var compact = true
    @Environment(Engine.self) private var engine

    var body: some View {
        let s = engine.state
        let who = n.str("actorId").flatMap { s.users[$0] }
        let c = InboxModel.comment(for: n, in: s)
        HStack(alignment: .top, spacing: 12) {
            if let who {
                TKAvatar(name: who.string("name"), src: who.str("avatar"), color: who.str("color"), size: .sm).accessibilityHidden(true)
            } else {
                TKIcon(InboxModel.kind(of: n.string("kind"))?.icon ?? "bell", size: 14).foregroundStyle(TK.textPrimary)
                    .frame(width: 28, height: 28).background(TK.surfaceMuted, in: .circle)
            }
            VStack(alignment: .leading, spacing: 4) {
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text(InboxModel.line(n, task: task, in: s))
                        .tkFont(.control(13, n.bool("read") ? .regular : .medium)).lineHeight(.multiple(factor: 1.35))
                        .foregroundStyle(TK.textPrimary).multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Text(T.relTime(n.num("at") ?? Clock.nowMs)).tkFont(.meta).foregroundStyle(TK.textTertiary).lineLimit(1).fixedSize()
                    if !n.bool("read") {
                        Circle().fill(TK.textDanger).frame(width: 8, height: 8).alignmentGuide(.firstTextBaseline) { $0.height + 0.5 }
                            .accessibilityElement().accessibilityLabel(Text("Unread"))
                    }
                }
                if let c {
                    if compact {
                        Text(c.string("body")).tkFont(.meta).foregroundStyle(TK.textSecondary).lineLimit(2).multilineTextAlignment(.leading)
                            .padding(.vertical, 4).padding(.horizontal, 8).frame(maxWidth: .infinity, alignment: .leading)
                            .background(TK.surfacePage, in: .rect(cornerRadius: 4))
                    } else {
                        HStack(alignment: .bottom, spacing: 8) {
                            Text(c.string("body")).tkFont(.bodySm).foregroundStyle(TK.textPrimary).lineLimit(4).multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                                .padding(.vertical, 8).padding(.horizontal, 12).frame(maxWidth: .infinity, alignment: .leading)
                                .background(TK.surfacePage, in: .rect(cornerRadius: 5))
                            like(c, s)
                        }
                    }
                }
            }
        }
    }

    private func like(_ c: Doc, _ s: AppState) -> some View {
        let liked = c.doc("reactions").strings("like").filter { s.users[$0] != nil }
        let names = liked.compactMap { s.users[$0].map { WorkText.first($0.string("name")) } }.joined(separator: ", ")
        return InboxAction(icon: "thumbs-up", label: liked.isEmpty ? "Like" : "\(liked.count)", on: liked.contains(s.userId)) {
            if let task { engine.inboxToggleReaction(task.id, c.id) }
        }
        .accessibilityLabel(Text(liked.isEmpty ? "Like this comment" : "Liked by " + names))
    }
}

/// `ActionButton`: 28 tall, hairline border, filled with the hero tint when on.
struct InboxAction: View {
    let icon: String
    let label: String
    var on = false
    let run: () -> Void

    var body: some View {
        Button(action: run) { InboxActionLabel(icon: icon, label: label, on: on) }
            .buttonStyle(.plain).tkHitSlop()
            .accessibilityAddTraits(on ? .isSelected : [])
    }
}

struct InboxActionLabel: View {
    let icon: String
    let label: String
    var on = false

    var body: some View {
        HStack(spacing: 8) { TKIcon(icon, size: 13); Text(label).lineLimit(1) }
            .tkFont(.labelSm).foregroundStyle(TK.textPrimary)
            .padding(.horizontal, 9).frame(minHeight: 28)
            .background(on ? TK.hero : TK.surfaceDefault, in: .rect(cornerRadius: 4))
            .overlay(RoundedRectangle(cornerRadius: 4).strokeBorder(TK.borderSubtle, lineWidth: 1))
            .contentShape(.rect)
    }
}
