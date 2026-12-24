import SwiftUI

/// Home's Inbox preview (MyHome.jsx `HomeInbox`): one row per task, unread first, five at most.
struct HomeInboxCard: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @State private var cut = false
    @Environment(\.dynamicTypeSize) private var textSize

    var body: some View {
        let s = engine.state
        let groups = InboxModel.groups(InboxModel.mine(s).filter { !$0.bool("archived") }, in: s)
        let unread = groups.count(where: \.unread)
        VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 8) {
                Text("INBOX").workFont(.section).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
                if unread > 0 {
                    Text("\(unread)").workFont(TKType(size: 11, weight: .medium, lineHeight: 1.2, relativeTo: .caption2)).foregroundStyle(.white)
                        .padding(.horizontal, 7).frame(minWidth: 20, minHeight: 20).background(TK.unread, in: .capsule)
                        .accessibilityLabel(Text("\(unread) unread"))
                }
                Spacer(minLength: 0)
                TKButton("Open Inbox", iconRight: "arrow-right", variant: .subtle, size: .sm) { router.go(.inbox) }
            }
            .frame(minHeight: 30)
            .padding(.bottom, 16)
            if groups.isEmpty {
                VStack(spacing: 12) {
                    TKIcon("circle-check", size: 24).foregroundStyle(TK.textSuccess)
                        .frame(width: 48, height: 48).background(TK.surfaceSuccessSubtle, in: .circle)
                    Text("You’re all caught up").workFont(TKType(size: 13, weight: .medium, lineHeight: 1.2, relativeTo: .subheadline)).foregroundStyle(TK.textPrimary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .padding(.bottom, 16)
            } else {
                ScrollView {
                    VStack(spacing: 8) {
                        ForEach(groups.prefix(5)) { row($0) }
                        if groups.count > 5 {
                            Button("\(groups.count - 5) more in your inbox") { router.go(.inbox) }
                                .buttonStyle(.plain).workFont(.meta).foregroundStyle(TK.textSecondary).padding(.vertical, 4).tkHitSlop()
                        }
                    }
                    .padding(.bottom, 16)
                }
                .scrollIndicators(.hidden)
                .fixedSize(horizontal: false, vertical: textSize > .xLarge)
                .contentMargins(.horizontal, 20, for: .scrollContent)
                .onScrollGeometryChange(for: Bool.self) { $0.contentOffset.y > 0.5 } action: { _, now in cut = now }
                .padding(.horizontal, -20)
                .overlay(alignment: .top) { if cut { Rectangle().fill(TK.borderDefault.opacity(0.5)).frame(height: 1).padding(.horizontal, -20) } }
            }
        }
        .padding(.top, 17).padding(.horizontal, 21)
        .frame(maxWidth: .infinity)
        .homeCardHeight(textSize)
        .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
        .clipShape(.rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.borderSubtle, lineWidth: 1))
    }

    private func row(_ g: InboxModel.Group) -> some View {
        Button { InboxModel.open(g, at: g.latest, engine: engine, router: router) } label: {
            VStack(alignment: .leading, spacing: 8) {
                if let t = g.task {
                    Text(t.string("title")).workFont(.control(13, g.unread ? .semibold : .medium), line: 1.3)
                       .foregroundStyle(TK.textPrimary).lineLimit(1)
                }
                InboxUpdate(n: g.latest, task: g.task)
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(TK.row, in: .rect(cornerRadius: 7))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }
}
