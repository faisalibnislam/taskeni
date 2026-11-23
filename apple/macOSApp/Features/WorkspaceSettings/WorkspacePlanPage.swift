import AppKit
import SwiftUI
import TaskeniKit

/// Workspace › Plan & Billing (`BillingTab.jsx`): the plan and its status, upgrading or changing
/// it, cancelling, billing details and invoices in Polar's portal, and Keni AI credit packs. The
/// Mac app is a direct download, so checkout opens in the browser; owners and admins manage it.
struct WorkspacePlanPage: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var interval = "year"
    @State private var busy: String?
    @State private var confirm: SettingsConfirm?
    @State private var error: String?
    @State private var waitingForBrowser = false

    var body: some View {
        Group {
            if let b = WorkspacePlan.billing {
                form(b)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .workspacePage()
        .task {
            await SettingsLoader.load()
            if !SettingsDemo.isOn { await account.loadWorkspace() }
            if let i = WorkspacePlan.billing?.subscription?.interval { interval = i }
        }
        .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
            // Back from checkout or the billing portal in the browser: read the plan again.
            guard waitingForBrowser, !SettingsDemo.isOn else { return }
            waitingForBrowser = false
            Task { await account.loadWorkspace() }
        }
        .settingsConfirm($confirm)
        .settingsError($error, title: String(localized: "Couldn't Change the Plan"))
    }

    private func form(_ b: WorkspaceBilling) -> some View {
        Form {
            current(b)
            if !b.configured {
                Section { Text("Billing isn't set up on this server yet.").foregroundStyle(Palette.secondary) }
            }
            if b.configured, !b.complimentary { plans(b) }
            if b.configured { credits(b) }
        }
    }

    // MARK: current plan

    private func current(_ b: WorkspaceBilling) -> some View {
        Section {
            HStack(alignment: .center, spacing: 14) {
                SettingsTile(icon: Self.icon(b.plan), tone: Self.tone(b.plan))
                    .scaleEffect(1.4)
                    .frame(width: 36, height: 36)
                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 8) {
                        Text(b.planName).font(.title2.weight(.semibold)).foregroundStyle(Palette.ink)
                        if let line = b.statusLine { SettingsTag(text: line.tag, tone: line.tone.rawValue) }
                        if b.complimentary { SettingsTag(text: String(localized: "Complimentary"), tone: "lavender") }
                    }
                    Text(b.membersLine).font(.subheadline).foregroundStyle(Palette.secondary)
                    if let text = b.statusLine?.text, !text.isEmpty {
                        Text(text).font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                    if let pending = b.pendingLine { Text(pending).font(.subheadline).foregroundStyle(Palette.secondary) }
                    if b.complimentary { Text("Set up by Taskeni; nothing to pay.").font(.subheadline).foregroundStyle(Palette.secondary) }
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("workspace.plan.current")

            if b.canManage, b.hasCustomer || b.subscription != nil {
                HStack(spacing: 8) {
                    if b.hasCustomer {
                        Button { openPortal() } label: { Label("Billing Details and Invoices", lucide: "arrow-up-right") }
                            .disabled(busy != nil)
                            .help("Opens Polar's billing portal in your browser")
                    }
                    Spacer()
                    if let s = b.subscription {
                        if s.cancelAtPeriodEnd {
                            Button("Keep \(b.planName)") { setCancel(false, b) }.disabled(busy != nil)
                        } else {
                            Button(s.status == "trialing" ? "Cancel Trial…" : "Cancel Plan…") { setCancel(true, b) }.disabled(busy != nil)
                        }
                    }
                    if busy == "portal" || busy == "cancel" { ProgressView().controlSize(.small) }
                }
            }
            if !b.canManage {
                Text("Only the workspace owner or an admin can change the plan.").foregroundStyle(Palette.secondary)
            }
        } header: {
            Text("Current Plan")
        } footer: {
            Text("Per member. Guests are free.").foregroundStyle(Palette.secondary)
        }
    }

    // MARK: plans

    private func plans(_ b: WorkspaceBilling) -> some View {
        Section {
            Picker("Billing", selection: $interval) {
                Text(b.yearlySaving > 0 ? "Yearly · Save \(b.yearlySaving)%" : "Yearly").tag("year")
                Text("Monthly").tag("month")
            }
            .pickerStyle(.segmented)
            .accessibilityIdentifier("workspace.plan.interval")
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .top, spacing: 12) { planCards(b) }
                VStack(spacing: 12) { planCards(b) }
            }
            .padding(.vertical, 4)
        } header: {
            Text(b.subscription == nil ? "Upgrade" : "Change Plan")
        } footer: {
            let n = max(1, b.members)
            Text("Prices are per member a month. \(n) \(n == 1 ? "member" : "members") today; seats follow your team as people join or leave. Payments are handled by Polar, our merchant of record, who also handles sales tax and VAT.\(b.trialAvailable && b.subscription == nil ? " The trial needs a card; cancel any time before it ends and you won't be charged." : "")")
                .foregroundStyle(Palette.secondary)
        }
    }

    @ViewBuilder
    private func planCards(_ b: WorkspaceBilling) -> some View {
        ForEach(["pro", "business"], id: \.self) { id in
            PlanCard(plan: id, billing: b, interval: interval, busy: busy == id) {
                choose(id, b)
            }
        }
    }

    // MARK: credits

    private func credits(_ b: WorkspaceBilling) -> some View {
        Section {
            Text(b.topupCredits > 0 ? "\(Int(b.topupCredits.rounded()).formatted()) top-up credits left." : "No top-up credits right now.")
                .foregroundStyle(Palette.ink)
            if b.canManage, !b.packs.isEmpty {
                HStack(spacing: 8) {
                    ForEach(b.packs) { p in
                        Button("\(p.credits.formatted()) Credits · \(WorkspaceBilling.money(p.priceUsd))") { buy(p) }
                            .disabled(busy != nil)
                    }
                    if busy?.hasPrefix("credits") == true { ProgressView().controlSize(.small) }
                }
            }
        } header: {
            Text("Keni AI Credits")
        } footer: {
            Text("Used after the monthly allowance. They don't expire.").foregroundStyle(Palette.secondary)
        }
    }

    // MARK: actions

    private static func icon(_ plan: String) -> String {
        switch plan {
        case "business": "briefcase"
        case "pro": "sparkles"
        default: "rocket"
        }
    }

    private static func tone(_ plan: String) -> String {
        switch plan {
        case "business": "lavender"
        case "pro": "peach"
        default: "green"
        }
    }

    private func choose(_ plan: String, _ b: WorkspaceBilling) {
        guard b.subscription != nil else {
            openInBrowser(plan) { client, wsId in
                try await client.action("billing:checkout", ["wsId": .string(wsId), "plan": .string(plan), "interval": .string(interval)])
            }
            return
        }
        let up = b.isUpgrade(to: plan, interval: interval)
        let end = b.subscription?.currentPeriodEnd.map { ", " + Date(ms: $0).formatted(.dateTime.month(.wide).day().year()) } ?? ""
        let chosen = interval
        confirm = SettingsConfirm(
            title: String(localized: "Switch to \(WorkspaceBilling.planName(plan)) (\(chosen == "year" ? "Yearly" : "Monthly"))?"),
            message: up
                ? String(localized: "The change starts now. You're charged the difference for the rest of this period, and the new price from the next renewal.")
                : String(localized: "The change starts at the next renewal\(end). Until then nothing changes."),
            action: String(localized: "Switch Plan"), destructive: false) { _ in
                run(plan, ok: up ? String(localized: "You're on \(WorkspaceBilling.planName(plan))") : String(localized: "Plan change scheduled")) { client, wsId in
                    _ = try await client.action("billing:changePlan", ["wsId": .string(wsId), "plan": .string(plan), "interval": .string(chosen)])
                }
            }
    }

    private func setCancel(_ on: Bool, _ b: WorkspaceBilling) {
        let go = {
            run("cancel", ok: on ? String(localized: "Plan cancelled") : String(localized: "Plan continues")) { client, wsId in
                _ = try await client.action("billing:setCancel", ["wsId": .string(wsId), "cancel": .bool(on)])
            }
        }
        guard on else { go(); return }
        let end = b.subscription?.currentPeriodEnd.map { Date(ms: $0).formatted(.dateTime.month(.wide).day().year()) } ?? String(localized: "the end of the period")
        confirm = SettingsConfirm(
            title: String(localized: "Cancel \(b.planName)?"),
            message: b.subscription?.status == "trialing"
                ? String(localized: "The trial ends without a charge and the workspace moves to Free. Your boards and tasks stay.")
                : String(localized: "It stays on \(b.planName) until \(end), then moves to Free. Your boards and tasks stay; Pro features pause and new members are limited to 10."),
            action: String(localized: "Cancel Plan")) { _ in go() }
    }

    private func openPortal() {
        openInBrowser("portal") { client, wsId in try await client.action("billing:portal", ["wsId": .string(wsId)]) }
    }

    private func buy(_ pack: WorkspaceBilling.Pack) {
        openInBrowser(pack.key) { client, wsId in
            try await client.action("billing:buyCredits", ["wsId": .string(wsId), "pack": .string(pack.key)])
        }
    }

    /// Runs an action that answers with a URL (checkout, the portal) and opens it in the browser.
    private func openInBrowser(_ id: String, _ work: @escaping (ConvexClient, String) async throws -> JSONValue) {
        if SettingsDemo.isOn {
            SettingsDemo.toast(String(localized: "Sample data: checkout opens in your browser."), icon: "info")
            return
        }
        busy = id
        Task {
            defer { busy = nil }
            do {
                guard let client = AppState.shared.session.convex(), let wsId = account.wsId else { throw ConvexClient.Failure.signedOut }
                let r = try await work(client, wsId)
                guard let s = r["url"].string, let url = URL(string: s) else { throw ConvexClient.Failure.server("") }
                waitingForBrowser = true
                NSWorkspace.shared.open(url)
                SettingsDemo.toast(String(localized: "Finish in your browser"), icon: "arrow-up-right")
            } catch {
                self.error = errorText(error)
            }
        }
    }

    private func run(_ id: String, ok: String, _ work: @escaping (ConvexClient, String) async throws -> Void) {
        busy = id
        Task {
            defer { busy = nil }
            if let e = await SettingsDemo.attempt({
                guard let client = AppState.shared.session.convex(), let wsId = account.wsId else { throw ConvexClient.Failure.signedOut }
                try await work(client, wsId)
                await account.loadWorkspace()
            }) {
                error = e
            } else if !SettingsDemo.isOn {
                SettingsDemo.toast(ok)
            }
        }
    }
}

/// One paid plan: its price per member, the total for the team, what it adds, and its button.
private struct PlanCard: View {
    let plan: String
    let billing: WorkspaceBilling
    let interval: String
    let busy: Bool
    let choose: () -> Void

    private var sub: WorkspaceBilling.Subscription? { billing.subscription }
    private var current: Bool { sub?.plan == plan && sub?.interval == interval }
    private var trial: Bool { plan == "pro" && sub == nil && billing.trialAvailable }

    private var buttonTitle: String {
        let name = WorkspaceBilling.planName(plan)
        if current { return String(localized: "Your Plan") }
        if let sub { return sub.plan == plan ? String(localized: "Switch to \(name) \(interval == "year" ? "Yearly" : "Monthly")") : String(localized: "Switch to \(name)") }
        return trial ? String(localized: "Start \(billing.trialDays)-Day Free Trial") : String(localized: "Choose \(name)")
    }

    var body: some View {
        let each = billing.perMember(plan, interval)
        let n = max(1, billing.members)
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(WorkspaceBilling.planName(plan)).font(.title3.weight(.semibold)).foregroundStyle(Palette.ink)
                if current { SettingsTag(text: String(localized: "Current"), tone: "green") }
            }
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(WorkspaceBilling.money(each)).font(.title.weight(.semibold).monospacedDigit()).foregroundStyle(Palette.ink)
                Text("per member / month").font(.subheadline).foregroundStyle(Palette.secondary)
            }
            Text("\(WorkspaceBilling.money(billing.total(plan, interval))) \(interval == "year" ? "a year" : "a month") for \(n) \(n == 1 ? "member" : "members")\(trial ? ", after a \(billing.trialDays)-day free trial" : "")")
                .font(.subheadline).foregroundStyle(Palette.secondary)
                .fixedSize(horizontal: false, vertical: true)
            VStack(alignment: .leading, spacing: 4) {
                ForEach(WorkspaceBilling.highlights(plan), id: \.self) { h in
                    Label {
                        Text(h).fixedSize(horizontal: false, vertical: true)
                    } icon: {
                        Icon("check", size: 12, relativeTo: .subheadline).foregroundStyle(Palette.success)
                    }
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
                }
            }
            Spacer(minLength: 0)
            if billing.canManage {
                Group {
                    if !current, (plan == "business" && sub?.plan != "business") || (plan == "pro" && sub == nil) {
                        Button(action: choose) { Text(buttonTitle).frame(maxWidth: .infinity) }
                            .buttonStyle(.prominent)
                    } else {
                        Button(action: choose) { Text(buttonTitle).frame(maxWidth: .infinity) }
                    }
                }
                .disabled(current || busy)
                .overlay(alignment: .trailing) { if busy { ProgressView().controlSize(.small).padding(.trailing, 8) } }
                .accessibilityIdentifier("workspace.plan.choose.\(plan)")
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(Palette.raised, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
        .overlay {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .strokeBorder(current ? Palette.accent.opacity(0.5) : Palette.separator, lineWidth: current ? 1 : 0.5)
        }
        .accessibilityElement(children: .contain)
    }
}

/// Workspace › Keni AI (`AiSection`): on or off for everyone, and this month's credits.
struct WorkspaceKeniPage: View {
    private var account: AccountStore { AccountStore.shared }
    @Environment(\.showWorkspacePage) private var showPage
    @State private var error: String?

    var body: some View {
        Form {
            if let ai = WorkspacePlan.ai {
                if ai["configured"].bool != true {
                    Section { Text("Keni AI isn't set up on this server yet.").foregroundStyle(Palette.secondary) }
                } else {
                    Section {
                        Toggle(isOn: Binding(get: { ai["enabled"].bool ?? false }, set: { set($0) })) {
                            SettingsTwoLine(String(localized: "Keni AI for This Workspace"),
                                            detail: String(localized: "Catch-ups, summaries, suggested steps, Keni AI search and the Keni AI panel (⌘J)."))
                        }
                        .toggleStyle(TaskeniSwitchStyle())
                        .disabled(!account.canManage && !SettingsDemo.isOn)
                        .accessibilityIdentifier("workspace.keni.toggle")
                    } footer: {
                        Text("You review every suggestion before anything changes. While it's off, nothing from this workspace is sent anywhere.")
                            .foregroundStyle(Palette.secondary)
                    }
                    usage(ai)
                    if !account.canManage && !SettingsDemo.isOn {
                        Section { Text("Ask an owner or admin to change Keni AI settings.").foregroundStyle(Palette.secondary) }
                    }
                    if ai["exhausted"].bool == true {
                        Section {
                            Label("This month's Keni AI credits are used up. Keni AI comes back on the 1st, or when an owner adds a top-up.", lucide: "triangle-alert")
                                .foregroundStyle(Palette.warning)
                        }
                    }
                }
            } else {
                ProgressView().frame(maxWidth: .infinity)
            }
        }
        .workspacePage()
        .task {
            await SettingsLoader.load()
            if !SettingsDemo.isOn { await account.loadWorkspace() }
        }
        .settingsError($error, title: String(localized: "Couldn't Save Keni AI Settings"))
    }

    @ViewBuilder
    private func usage(_ ai: JSONValue) -> some View {
        if let used = ai["used"].double, let allowance = ai["allowance"].double, allowance > 0 {
            Section {
                VStack(alignment: .leading, spacing: 8) {
                    LabeledContent("Credits This Month") {
                        Text("\(Int(used.rounded()).formatted()) of \(Int(allowance).formatted())").monospacedDigit()
                    }
                    ProgressView(value: min(used / allowance, 1))
                        .tint(used >= allowance ? Palette.warning : Palette.accent)
                        .accessibilityHidden(true)
                }
                .accessibilityElement(children: .combine)
                if let topup = ai["topup"].double, topup > 0 {
                    LabeledContent("Top-Up Credits Left", value: Int(topup.rounded()).formatted())
                }
                Button("Plans and Top-Ups…") { showPage(.plan) }
            } header: {
                Text("Usage")
            } footer: {
                Text("Credits follow what each request costs; a quick helper uses a fraction of one, a long recap several. The allowance renews on the 1st.")
                    .foregroundStyle(Palette.secondary)
            }
        }
    }

    private func set(_ on: Bool) {
        Task {
            if let e = await SettingsDemo.attempt({ try await account.setAI(on) }) { error = e }
            else if !SettingsDemo.isOn { SettingsDemo.toast(on ? String(localized: "Keni AI on") : String(localized: "Keni AI off")) }
        }
    }
}
