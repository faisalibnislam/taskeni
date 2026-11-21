import SwiftUI
import TaskeniKit
import UserNotifications

struct SectionLabel: View {
    let title: String
    let count: Int?
    let color: Color
    var body: some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(title)
                .font(TK.Font.label)
                .foregroundStyle(Theme.ink2)
            if let count { Text("\(count)").font(TK.Font.secondary.monospacedDigit()).foregroundStyle(Theme.ink3) }
        }
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
}

struct StatCard: View {
    let value: Int?
    let label: String
    let tone: Tone
    let icon: String
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                TKIcon(TKIconLibrary.lucide(icon), size: 16)
                    .font(TK.Font.secondaryMedium)
                    .foregroundStyle(tone.fg)
                // Until Home loads, a placeholder block instead of a dash.
                Text(value.map(String.init) ?? "00")
                    .font(.display(34))
                    .monospacedDigit()
                    .foregroundStyle(Theme.ink)
                    .contentTransition(.numericText())
                    .redacted(reason: value == nil ? .placeholder : [])
                Text(label)
                    .font(TK.Font.label)
                    .foregroundStyle(Theme.ink2)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(16)
            .background(tone.bg, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(value ?? 0) \(label)")
        .accessibilityAddTraits(.isButton)
        .tkAnimation(TK.Motion.spring, value: value)
    }
}

struct BoardGlanceCard: View {
    let board: HomeData.BoardGlance
    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .top) {
                BoardTile(id: board.id, icon: board.icon, colorHex: board.colorHex, size: 34)
                Spacer(minLength: 4)
                if board.overdue > 0 {
                    Text("\(board.overdue) late")
                        .font(TK.Font.caption)
                        .foregroundStyle(Theme.danger)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background { Capsule().fill(Theme.danger.opacity(0.12)) }
                } else if board.private {
                    TKIcon("lock", size: 12).foregroundStyle(Theme.ink3).accessibilityLabel("Private")
                }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(board.name)
                    .font(TK.Font.bodyMedium)
                    .foregroundStyle(Theme.ink)
                    .lineLimit(1)
                Text(board.open == 1 ? "1 open task" : "\(board.open) open tasks")
                    .font(TK.Font.meta)
                    .foregroundStyle(Theme.ink3)
            }
            // How much of the board's recent work is done.
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(Theme.muted)
                    Capsule().fill(Theme.success).frame(width: max(board.progress > 0 ? 6 : 0, geo.size.width * board.progress))
                }
            }
            .frame(height: 5)
            .accessibilityHidden(true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(board.name), \(board.open) open\(board.overdue > 0 ? ", \(board.overdue) overdue" : ""), \(Int((board.progress * 100).rounded()))% done")
        .accessibilityHint("Opens the board")
    }
}

/// Cards that dip slightly when pressed.
struct PressableCardStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? TK.Motion.pressScale : 1)
            .opacity(configuration.isPressed ? 0.9 : 1)
            .animation(TK.Motion.press(configuration.isPressed), value: configuration.isPressed)
    }
}

struct SkeletonRow: View {
    var body: some View {
        HStack(spacing: 12) {
            Circle().fill(Theme.muted).frame(width: 24, height: 24)
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 4).fill(Theme.muted).frame(height: 12)
                RoundedRectangle(cornerRadius: 4).fill(Theme.muted).frame(width: 140, height: 10)
            }
        }
        .padding(.vertical, 8)
        .redacted(reason: .placeholder)
        .accessibilityHidden(true)
    }
}

/// Asks for notifications in context, before the system prompt.
struct NotificationsCard: View {
    let enable: () -> Void
    let dismiss: () -> Void
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            TKIcon("bell", size: 20)
                .foregroundStyle(Tone.of("peach").fg)
                .frame(width: 40, height: 40)
                .background(Tone.of("peach").bg, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
            VStack(alignment: .leading, spacing: 8) {
                Text("Know when someone needs you").font(TK.Font.cardTitle).foregroundStyle(TK.ink)
                Text("Only mentions, assignments and reminders.")
                    .font(TK.Font.bodySm).foregroundStyle(TK.ink2).fixedSize(horizontal: false, vertical: true)
                HStack(spacing: 8) {
                    TKButton("Turn on", variant: .primary, size: .sm, action: enable)
                    TKButton("Not now", variant: .subtle, size: .sm, action: dismiss)
                }
                .padding(.top, 8)
            }
            Spacer(minLength: 0)
        }
        .tkCard(padding: 14)
    }
}
