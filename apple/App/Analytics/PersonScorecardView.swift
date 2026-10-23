import Charts
import SwiftUI

/// One person's scorecard, as on the web: their numbers against the team average, what they
/// completed each week, and their latest updates on their tasks.
struct PersonScorecardView: View {
    let person: AccountStore.Profile
    let analytics: TeamAnalytics
    let open: (String) -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let card = analytics.scorecard(person.id)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        Avatar(name: person.name, color: person.color ?? "gray", image: person.avatar, size: 48)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(person.name).font(.geist(.title3).weight(.semibold)).foregroundStyle(Theme.ink)
                            Text("\(person.title?.isEmpty == false ? person.title! : "Member") · last 30 days unless noted")
                                .font(.geist(.footnote)).foregroundStyle(Theme.ink2)
                        }
                    }
                    .accessibilityElement(children: .combine)

                    LazyVGrid(columns: [GridItem(.adaptive(minimum: 150), spacing: 10)], spacing: 10) {
                        ForEach(card.stats) { s in stat(s) }
                    }

                    AnalyticsCard("Completed per week", subtitle: "Last 8 weeks") {
                        let labels = analytics.weekWindows.enumerated().map { i, w in i == 7 ? "Now" : AClock.short(analytics.clock.dayOf(w.hi)) }
                        Chart {
                            ForEach(card.weeks.indices, id: \.self) { i in
                                BarMark(x: .value("Week", labels[i]), y: .value("Done", card.weeks[i]))
                                    .foregroundStyle(i == 7 ? Theme.yellow : Theme.info)
                                    .cornerRadius(3)
                                    .accessibilityLabel(i == 7 ? "This week" : "Week to \(labels[i])")
                                    .accessibilityValue("\(card.weeks[i]) done")
                            }
                        }
                        .chartXAxis { AxisMarks { _ in AxisValueLabel().font(.geist(.caption2)) } }
                        .chartYAxis { AxisMarks(position: .leading) { _ in AxisGridLine(); AxisValueLabel().font(.geist(.caption2)) } }
                        .frame(height: 140)
                    }

                    AnalyticsCard("Recent updates") {
                        if card.updates.isEmpty {
                            Text("No updates on their tasks yet.").font(.geist(.subheadline)).foregroundStyle(Theme.ink2)
                        }
                        ForEach(Array(card.updates.enumerated()), id: \.offset) { _, u in
                            Button {
                                dismiss()
                                open(u.task.key)
                            } label: {
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("\(u.text.prefix(1).uppercased() + u.text.dropFirst()) · \(u.task.title)")
                                        .font(.geist(.subheadline)).foregroundStyle(Theme.ink).lineLimit(2)
                                    Text(Date(timeIntervalSince1970: u.at / 1000).formatted(.relative(presentation: .named)))
                                        .font(.geist(.caption)).foregroundStyle(Theme.ink3)
                                }
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(16)
            }
            .background(Theme.background)
            .navigationTitle(person.name)
            .inlineTitle()
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Done") { dismiss() } } }
        }
        #if os(macOS)
        .frame(minWidth: 520, minHeight: 560)
        #endif
    }

    private func stat(_ s: TeamAnalytics.Scorecard.Stat) -> some View {
        let tone = s.tone < 0 ? Theme.danger : (s.tone > 0 ? Theme.success : Theme.ink)
        return VStack(alignment: .leading, spacing: 4) {
            Text(s.label).font(.geist(.footnote).weight(.medium)).foregroundStyle(Theme.ink2)
            Text(s.format(s.value)).font(.geist(.title2).weight(.semibold)).foregroundStyle(tone).monospacedDigit()
            Text("Team average \(s.format(s.team))").font(.geist(.caption)).foregroundStyle(Theme.ink3)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .card()
        .accessibilityElement(children: .combine)
        .accessibilityValue(s.tone < 0 ? "Worse than the team average" : (s.tone > 0 ? "Better than the team average" : ""))
    }
}
