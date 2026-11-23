import Foundation
import TaskeniKit

/// The workspace's plan as `billing:status` reports it, and what the web's Plan & billing tab
/// derives from it (`BillingTab.jsx`): the status line, prices per member, plan highlights.
struct WorkspaceBilling: Equatable {
    struct Subscription: Equatable {
        var plan: String?
        var interval: String?
        var status: String
        var seats: Int?
        var currentPeriodEnd: Double?
        var cancelAtPeriodEnd: Bool
        var trialEnd: Double?
        var pendingPlan: String?
        var pendingInterval: String?
    }

    struct Pack: Equatable, Identifiable {
        var key: String
        var credits: Int
        var priceUsd: Double
        var id: String { key }
    }

    enum Tone: String { case blue, amber, green }

    struct StatusLine: Equatable {
        var tone: Tone
        var tag: String
        var text: String
    }

    var configured: Bool
    var canManage: Bool
    var plan: String
    var planName: String
    var members: Int
    var subscription: Subscription?
    var complimentary: Bool
    var trialAvailable: Bool
    var trialDays: Int
    var hasCustomer: Bool
    var topupCredits: Double
    var packs: [Pack]
    /// Live prices per member a month: plan → (monthly, yearly).
    var prices: [String: (month: Double, year: Double)]

    static func == (a: WorkspaceBilling, b: WorkspaceBilling) -> Bool {
        a.plan == b.plan && a.subscription == b.subscription && a.members == b.members && a.packs == b.packs
            && a.configured == b.configured && a.canManage == b.canManage && a.topupCredits == b.topupCredits
    }

    init(_ v: JSONValue) {
        configured = v["configured"].bool ?? false
        canManage = v["canManage"].bool ?? false
        plan = v["plan"].string ?? "free"
        planName = v["planName"].string ?? Self.planName(plan)
        members = v["members"].int ?? 1
        let s = v["subscription"]
        subscription = s.isNull ? nil : Subscription(
            plan: s["plan"].string, interval: s["interval"].string, status: s["status"].string ?? "active", seats: s["seats"].int,
            currentPeriodEnd: s["currentPeriodEnd"].double, cancelAtPeriodEnd: s["cancelAtPeriodEnd"].bool ?? false,
            trialEnd: s["trialEnd"].double, pendingPlan: s["pendingPlan"].string, pendingInterval: s["pendingInterval"].string)
        complimentary = v["complimentary"].bool ?? false
        trialAvailable = v["trialAvailable"].bool ?? false
        trialDays = v["trialDays"].int ?? 14
        hasCustomer = v["hasCustomer"].bool ?? false
        topupCredits = max(0, v["topupCredits"].double ?? 0)
        packs = v["packs"].array.compactMap { p in
            guard let key = p["key"].string else { return nil }
            return Pack(key: key, credits: p["credits"].int ?? 0, priceUsd: p["priceUsd"].double ?? 0)
        }
        var prices: [String: (Double, Double)] = [:]
        for (k, p) in v["prices"].object {
            if let m = p["priceMonthly"].double, let y = p["priceYearly"].double { prices[k] = (m, y) }
        }
        self.prices = prices
    }

    // MARK: plans (src/shared/plans.ts)

    static let defaultPrices: [String: (month: Double, year: Double)] = ["pro": (7.5, 6), "business": (15, 12)]

    static func planName(_ id: String?) -> String {
        switch id {
        case "pro": "Pro"
        case "business": "Business"
        default: "Free"
        }
    }

    /// What each paid plan adds (the web's highlights, after "Everything in …").
    static func highlights(_ plan: String) -> [String] {
        switch plan {
        case "pro": [
            "Unlimited members and guests",
            "Board automations",
            "Reports: cycle time, throughput, overdue trend",
            "Read-only share links for clients",
            "300 Keni AI credits per member a month, pooled",
            "Keni AI top-ups when you need more",
        ]
        case "business": [
            "1,000 Keni AI credits per member a month, pooled",
            "Audit log: who changed people, boards, and integrations",
            "Priority support",
        ]
        default: []
        }
    }

    /// The price per member a month on `interval` ("month" or "year").
    func perMember(_ plan: String, _ interval: String) -> Double {
        let p = prices[plan] ?? Self.defaultPrices[plan] ?? (0, 0)
        return interval == "year" ? p.year : p.month
    }

    /// How much yearly saves over monthly on Pro, in percent.
    var yearlySaving: Int {
        let m = perMember("pro", "month"), y = perMember("pro", "year")
        guard m > 0 else { return 0 }
        return Int(((1 - y / m) * 100).rounded())
    }

    /// The total for `members` on `plan`, a month or a year.
    func total(_ plan: String, _ interval: String) -> Double {
        let each = perMember(plan, interval)
        let n = Double(max(1, members))
        return interval == "year" ? each * 12 * n : each * n
    }

    var isBusiness: Bool { plan == "business" }

    static func money(_ usd: Double) -> String {
        usd == usd.rounded() ? "$\(Int(usd))" : String(format: "$%.2f", usd)
    }

    private static func day(_ ms: Double) -> String {
        Date(ms: ms).formatted(.dateTime.month(.wide).day().year())
    }

    /// The tag and sentence under the plan's name.
    var statusLine: StatusLine? {
        guard let s = subscription else { return nil }
        if s.status == "trialing", let end = s.trialEnd {
            return StatusLine(tone: .blue, tag: "Trial", text: s.cancelAtPeriodEnd
                ? "Trial ends \(Self.day(end)); the plan stops then."
                : "Free until \(Self.day(end)), then billed automatically.")
        }
        if s.status == "past_due" {
            return StatusLine(tone: .amber, tag: "Payment Failed", text: "The last payment didn’t go through. Update the card in Billing Details; Polar retries automatically.")
        }
        if s.cancelAtPeriodEnd, let end = s.currentPeriodEnd {
            return StatusLine(tone: .amber, tag: "Cancelled", text: "Ends \(Self.day(end)). The workspace moves to Free then.")
        }
        if let end = s.currentPeriodEnd { return StatusLine(tone: .green, tag: "Active", text: "Renews \(Self.day(end)).") }
        return StatusLine(tone: .green, tag: "Active", text: "")
    }

    /// "5 members · $6 per member a month, billed yearly for 5".
    var membersLine: String {
        var s = "\(members) member\(members == 1 ? "" : "s")"
        if let sub = subscription, let p = sub.plan, let i = sub.interval {
            s += " · \(Self.money(perMember(p, i))) per member a month, billed \(i == "year" ? "yearly" : "monthly") for \(sub.seats ?? members)"
        } else if subscription == nil, plan == "free" {
            s += " · up to 10 members on Free"
        }
        return s
    }

    /// "Switches to Business (yearly) on November 30, 2026.", when a change is scheduled.
    var pendingLine: String? {
        guard let s = subscription, let p = s.pendingPlan else { return nil }
        let interval = s.pendingInterval.map { " (\($0 == "year" ? "yearly" : "monthly"))" } ?? ""
        return "Switches to \(Self.planName(p))\(interval) on \(s.currentPeriodEnd.map(Self.day) ?? "the next renewal")."
    }

    /// Whether switching to `plan` on `interval` takes effect now (an upgrade) or at renewal.
    func isUpgrade(to plan: String, interval: String) -> Bool {
        guard let s = subscription else { return true }
        return (plan == "business" && s.plan == "pro") || (plan == s.plan && interval == "year" && s.interval == "month")
    }
}
