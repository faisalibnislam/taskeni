import SwiftUI
import TaskeniKit

/// The workspace's plan, read only: what it is, who it covers, and Keni AI credits.
struct PlanView: View {
    private var account: AccountStore { AccountStore.shared }

    var body: some View {
        Form {
            if let b = account.billing {
                Section {
                    HStack(spacing: 14) {
                        TKIcon(TKIconLibrary.lucide(icon(b["plan"].string), fallback: "sparkles"), size: 16)
                            .font(.geist(.title2).weight(.semibold))
                            .foregroundStyle(Theme.inkFixed)
                            .frame(width: 52, height: 52)
                            .background(Tone.of(tone(b["plan"].string)).solid, in: RoundedRectangle(cornerRadius: 8, style: .continuous))
                            .accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 3) {
                            Text(b["planName"].string ?? "Free").font(.geist(.title3).weight(.semibold)).foregroundStyle(Theme.ink)
                            Text(account.workspace?.name ?? "").font(.geist(.subheadline)).foregroundStyle(Theme.ink3)
                        }
                    }
                    .padding(.vertical, 6)
                    if let line = statusLine(b) { LabeledContent("Status", value: line) }
                    LabeledContent("Members", value: "\(b["members"].int ?? account.members.count)")
                }
                if let ai = account.ai, ai["configured"].bool == true {
                    Section {
                        LabeledContent("Keni AI", value: ai["enabled"].bool == true ? "On" : "Off")
                        if let used = ai["used"].double, let allowance = ai["allowance"].double, allowance > 0 {
                            VStack(alignment: .leading, spacing: 8) {
                                HStack {
                                    Text("Credits this month")
                                    Spacer()
                                    Text("\(Int(used.rounded())) of \(Int(allowance))").foregroundStyle(Theme.ink3).monospacedDigit()
                                }
                                TKBar(fraction: used / allowance, color: used >= allowance ? TK.stateDanger : TK.stateSuccess)
                            }
                            .accessibilityElement(children: .combine)
                        }
                        if let topup = ai["topup"].double, topup > 0 {
                            LabeledContent("Extra credits", value: "\(Int(topup))")
                        }
                        if ai["exhausted"].bool == true {
                            Text("This month's credits are used up. They refill at the start of next month.")
                                .font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                        }
                    } header: {
                        Text("Keni AI")
                    }
                }
            } else {
                Section { TKSpinner().foregroundStyle(TK.ink3).frame(maxWidth: .infinity) }
            }
        }
        .settingsPage("Plan")
        .task { await account.loadWorkspace() }
        .refreshable { await account.loadWorkspace() }
    }

    private func statusLine(_ b: JSONValue) -> String? {
        let sub = b["subscription"]
        if sub.isNull { return b["complimentary"].bool == true ? "Active" : nil }
        if let trial = sub["trialEnd"].double { return "Trial until \(Date(ms: trial).formatted(date: .abbreviated, time: .omitted))" }
        if let end = sub["currentPeriodEnd"].double {
            let date = Date(ms: end).formatted(date: .abbreviated, time: .omitted)
            return sub["cancelAtPeriodEnd"].bool == true ? "Ends \(date)" : "Active until \(date), then renews"
        }
        return "Active"
    }

    private func icon(_ plan: String?) -> String {
        switch plan {
        case "business": return "building.2.fill"
        case "pro": return "sparkles"
        default: return "leaf.fill"
        }
    }

    private func tone(_ plan: String?) -> String {
        switch plan {
        case "business": return "lavender"
        case "pro": return "peach"
        default: return "green"
        }
    }
}
