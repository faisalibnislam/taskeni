import SwiftUI
import TaskeniKit

/// One card in the Inbox list, as Mail draws a message: the unread dot, the board tile, the task's
/// title and the time, the latest update ("Marco commented: …") and a line with the key, the board,
/// the bookmark, the reminder and how many updates there are. Hover shows Read, Bookmark and
/// Archive (also in the context menu, the toolbar and on E, U, B).
struct InboxRow: View, Equatable {
    let group: InboxGroup
    let reminder: InboxReminder?
    let archiveTab: Bool
    /// Runs a hover action on this card (by its id, so the Inbox acts on its current list).
    let act: (InboxView.Action, String) -> Void
    /// Today, so "3:05 PM" becomes "Yesterday" after midnight (`DayClock`).
    let day: Date
    @State private var hovering = false

    nonisolated static func == (a: InboxRow, b: InboxRow) -> Bool {
        a.group == b.group && a.reminder == b.reminder && a.archiveTab == b.archiveTab && a.day == b.day
    }

    private var title: String { group.task?.title ?? MacInboxActions.line(group.newest) }

    var body: some View {
        let latest = group.newest
        HStack(alignment: .top, spacing: 8) {
            Circle()
                .fill(group.unread ? Palette.unread : .clear)
                .frame(width: 8, height: 8)
                .padding(.top, 5)
                .accessibilityHidden(true)
            leading
            VStack(alignment: .leading, spacing: 2) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text(title)
                        .font(group.unread ? .taskNameEmphasized : .taskName)
                        .foregroundStyle(group.task?.done == true ? Palette.tertiary : Palette.ink)
                        .strikethrough(group.task?.done == true, color: Palette.tertiary)
                        .lineLimit(1)
                    Spacer(minLength: 4)
                    Text(InboxTime.short(latest.at))
                        .font(.subheadline)
                        .foregroundStyle(group.unread ? Palette.ink : Palette.secondary)
                        .monospacedDigit()
                        .fixedSize()
                }
                if let preview = group.task == nil ? latest.comment?.body : MacInboxActions.preview(latest) {
                    Text(preview)
                        .font(.subheadline)
                        .foregroundStyle(Palette.secondary)
                        .lineLimit(2)
                        .frame(maxWidth: .infinity, alignment: .leading)
                }
                HStack(spacing: 6) {
                    if let t = group.task {
                        Text([t.key, t.board].filter { !$0.isEmpty }.joined(separator: " · "))
                            .font(.subheadline)
                            .foregroundStyle(Palette.tertiary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 4)
                    marks.opacity(hovering ? 0 : 1)
                }
                .frame(minHeight: 18)
            }
        }
        .padding(.vertical, 5)
        .opacity(group.unread ? 1 : 0.92)
        .contentShape(Rectangle())
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
        .accessibilityIdentifier("inbox.row")
        // The hover buttons sit outside the row's accessibility element: a tooltip (`help`) on a
        // child of an element that ignores its children sent macOS's accessibility into endless
        // recursion (a crash). The row's actions are its accessibility actions instead.
        .overlay(alignment: .bottomTrailing) {
            if hovering { hoverActions.padding(.bottom, 5).accessibilityHidden(true) }
        }
        .onHover { hovering = $0 }
    }

    @ViewBuilder private var leading: some View {
        if let t = group.task {
            BoardTile(id: t.boardId, icon: t.boardIcon, color: t.boardColorHex, size: 26)
        } else if let actor = group.newest.actor {
            Avatar(name: actor.name, color: actor.color, image: actor.avatar, size: 26)
        } else {
            Icon(InboxModel.kind(of: group.newest.kind)?.icon ?? "bell", size: 13)
                .foregroundStyle(Palette.secondary)
                .frame(width: 26, height: 26)
                .background(Palette.raised, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
        }
    }

    @ViewBuilder private var marks: some View {
        if reminder != nil {
            Icon("alarm-clock", size: 12, relativeTo: .subheadline, filled: true).foregroundStyle(Palette.info)
        }
        if group.bookmarked {
            Icon("bookmark", size: 12, relativeTo: .subheadline, filled: true).foregroundStyle(Palette.highlight)
        }
        if group.items.count > 1 {
            Text("\(group.items.count)")
                .font(.caption2.weight(.semibold))
                .monospacedDigit()
                .foregroundStyle(Palette.secondary)
                .padding(.horizontal, 5)
                .padding(.vertical, 1)
                .background(Palette.raised, in: Capsule())
                .overlay { Capsule().strokeBorder(Palette.separator, lineWidth: 0.5) }
        }
    }

    private var hoverActions: some View {
        HStack(spacing: 2) {
            Button { act(.toggleRead, group.id) } label: { Image(lucide: group.unread ? "eye" : "mail", size: 13) }
                .help(group.unread ? "Mark as Read (U)" : "Mark as Unread (U)")
                .accessibilityLabel(group.unread ? "Mark as Read" : "Mark as Unread")
            Button { act(.bookmark, group.id) } label: { Image(lucide: "bookmark", size: 13, filled: group.bookmarked) }
                .foregroundStyle(group.bookmarked ? Palette.highlight : Palette.secondary)
                .help(group.bookmarked ? "Remove Bookmark (B)" : "Bookmark (B)")
                .accessibilityLabel(group.bookmarked ? "Remove Bookmark" : "Bookmark")
                .accessibilityAddTraits(group.bookmarked ? .isSelected : [])
            Button { act(.archive, group.id) } label: { Image(lucide: archiveTab ? "archive-restore" : "archive", size: 13) }
                .help(archiveTab ? "Move to Inbox (E)" : "Archive (E)")
                .accessibilityLabel(archiveTab ? "Move to Inbox" : "Archive")
        }
        .buttonStyle(.icon)
        .foregroundStyle(Palette.secondary)
    }

    private var accessibilityText: String {
        var parts = [title]
        if group.unread { parts.append(String(localized: "unread")) }
        parts.append(MacInboxActions.preview(group.newest))
        parts.append(RelTime.text(group.newest.at))
        if let t = group.task { parts.append(t.board) }
        if group.items.count > 1 { parts.append(String(localized: "\(group.items.count) updates")) }
        if group.bookmarked { parts.append(String(localized: "bookmarked")) }
        if reminder != nil { parts.append(String(localized: "reminder set")) }
        return parts.joined(separator: ", ")
    }
}
