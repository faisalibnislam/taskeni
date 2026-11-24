import SwiftUI
import TaskeniKit

/// A page of Workspace Settings. The shared `SettingsPage` names most of them; the audit log and
/// Keni AI exist only here.
enum WorkspacePage: String, CaseIterable, Identifiable, Hashable {
    case workspace, members, plan, keni, integrations, developers, data, importData, trash, audit

    var id: String { rawValue }

    var title: String {
        switch self {
        case .workspace: String(localized: "Workspace")
        case .members: String(localized: "Members")
        case .plan: String(localized: "Plan & Billing")
        case .keni: String(localized: "Keni AI")
        case .integrations: String(localized: "Integrations")
        case .developers: String(localized: "API & Agents")
        case .data: String(localized: "Data & Backups")
        case .importData: String(localized: "Import")
        case .trash: String(localized: "Trash")
        case .audit: String(localized: "Audit Log")
        }
    }

    var icon: String {
        switch self {
        case .workspace: "briefcase"
        case .members: "users"
        case .plan: "credit-card"
        case .keni: "sparkles"
        case .integrations: "zap"
        case .developers: "code"
        case .data: "database"
        case .importData: "file-up"
        case .trash: "trash"
        case .audit: "eye"
        }
    }

    var tone: String {
        switch self {
        case .workspace: "peach"
        case .members: "blue"
        case .plan: "green"
        case .keni: "yellow"
        case .integrations: "pink"
        case .developers: "gray"
        case .data: "blue"
        case .importData: "green"
        case .trash: "red"
        case .audit: "lavender"
        }
    }

    /// The page a `SettingsPage` (a link, `router.openSettings(_:)`) names.
    init(_ page: SettingsPage) {
        switch page {
        case .members: self = .members
        case .plan: self = .plan
        case .integrations: self = .integrations
        case .developers: self = .developers
        case .data: self = .data
        case .trash: self = .trash
        case .importData: self = .importData
        default: self = .workspace
        }
    }

    static let groups: [(title: String, pages: [WorkspacePage])] = [
        (String(localized: "Workspace"), [.workspace, .members, .plan, .keni]),
        (String(localized: "Connected Apps"), [.integrations, .developers]),
        (String(localized: "Data"), [.data, .importData, .trash, .audit]),
    ]
}

/// Workspace Settings, in the main window's content column: the pages on the leading side (as
/// System Settings lists them), the selected page as a grouped form beside them. Opens at
/// `WorkspaceSettingsRouter.shared.page` and follows it when a link asks for another page.
struct WorkspaceSettingsView: View {
    @State private var page: WorkspacePage = .workspace
    @State private var opened = false
    private var router: WorkspaceSettingsRouter { WorkspaceSettingsRouter.shared }
    private var account: AccountStore { AccountStore.shared }

    var body: some View {
        HStack(spacing: 0) {
            pageList
                .frame(width: 208)
            Divider()
            WorkspacePageView(page: page)
                .id(page)
                .environment(\.showWorkspacePage, ShowWorkspacePage { page = $0 })
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(Palette.background)
        .navigationTitle("Workspace Settings")
        .navigationSubtitle(page.title)
        .task { await SettingsLoader.load() }
        .onAppear {
            guard !opened else { return }
            opened = true
            page = WorkspacePage(router.page)
            #if DEBUG
            // `--workspace-page <page>` (Debug): open a page SettingsPage doesn't name (audit, keni).
            let args = ProcessInfo.processInfo.arguments
            if let i = args.firstIndex(of: "--workspace-page"), i + 1 < args.count, let p = WorkspacePage(rawValue: args[i + 1]) {
                page = p
            }
            #endif
        }
        .onChange(of: router.page) { _, new in page = WorkspacePage(new) }
    }

    private var pageList: some View {
        List(selection: Binding(get: { page }, set: { if let p = $0 { page = p } })) {
            Section {
                WorkspaceHeaderRow()
            }
            ForEach(WorkspacePage.groups, id: \.title) { group in
                Section(group.title) {
                    ForEach(group.pages) { p in
                        SettingsRowLabel(p.title, icon: p.icon, tone: p.tone)
                            .badge(p == .workspace && !account.myInvitations.isEmpty ? account.myInvitations.count : 0)
                            .tag(p)
                            .accessibilityIdentifier("workspace.page.\(p.rawValue)")
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .accessibilityLabel("Workspace Settings Pages")
        .accessibilityIdentifier("workspace.pages")
    }
}

/// The workspace's picture and name above the page list.
private struct WorkspaceHeaderRow: View {
    private var account: AccountStore { AccountStore.shared }

    var body: some View {
        let name = account.workspace?.name ?? AppState.shared.linkInfo?.workspaceName ?? String(localized: "Workspace")
        let count = account.workspace?.memberIds?.count ?? 0
        HStack(spacing: 10) {
            WorkspaceTile(name: name, picture: account.workspacePicture, size: 32)
            VStack(alignment: .leading, spacing: 1) {
                Text(name).font(.headline).foregroundStyle(Palette.ink).lineLimit(1)
                Text(count == 1 ? "1 member" : "\(count) members").font(.subheadline).foregroundStyle(Palette.secondary)
            }
        }
        .padding(.vertical, 4)
        .selectionDisabled()
        .accessibilityElement(children: .combine)
    }
}

/// The selected page.
struct WorkspacePageView: View {
    let page: WorkspacePage

    var body: some View {
        switch page {
        case .workspace: WorkspaceGeneralPage()
        case .members: WorkspaceMembersPage()
        case .plan: WorkspacePlanPage()
        case .keni: WorkspaceKeniPage()
        case .integrations: WorkspaceIntegrationsPage()
        case .developers: WorkspaceDevelopersPage()
        case .data: WorkspaceDataPage()
        case .importData: WorkspaceImportPage()
        case .trash: WorkspaceTrashPage()
        case .audit: WorkspaceAuditPage()
        }
    }
}

extension EnvironmentValues {
    /// Moves Workspace Settings to another page ("Members and Invitations…", "Plans and Top-Ups…").
    @Entry var showWorkspacePage = ShowWorkspacePage { _ in }
}

/// Moves Workspace Settings to a page. Equal to every other, so setting it never invalidates
/// the pages (it always writes the same `@State`).
struct ShowWorkspacePage: Equatable {
    let go: @MainActor (WorkspacePage) -> Void
    @MainActor func callAsFunction(_ page: WorkspacePage) { go(page) }
    static func == (a: ShowWorkspacePage, b: ShowWorkspacePage) -> Bool { true }
}

extension View {
    /// A Workspace Settings page: a grouped form on Taskeni's background. The window's title says
    /// "Workspace Settings" and the subtitle names the page, so pages don't set their own.
    func workspacePage() -> some View {
        formStyle(.grouped)
            .scrollContentBackground(.hidden)
            .background(Palette.background)
    }

    /// The sheets Workspace Settings opens: Mac-sized, with a title above the form.
    func workspaceSheet(width: CGFloat = 480, minHeight: CGFloat = 300) -> some View {
        formStyle(.grouped)
            .frame(width: width)
            .frame(minHeight: minHeight)
    }
}

/// Which plan the workspace is on, the way pages gate features: the billing status when it has
/// loaded (the sample Business plan in the demo), else the workspace's own plan.
@MainActor
enum WorkspacePlan {
    static var billing: WorkspaceBilling? {
        #if DEBUG
        if SettingsDemo.isOn { return WorkspaceBilling(WorkspaceFixtures.billing) }
        #endif
        return AccountStore.shared.billing.map(WorkspaceBilling.init)
    }

    static var plan: String { billing?.plan ?? AccountStore.shared.workspace?.plan ?? "free" }
    static var isBusiness: Bool { plan == "business" }

    static var ai: JSONValue? {
        #if DEBUG
        if SettingsDemo.isOn { return WorkspaceFixtures.ai }
        #endif
        return AccountStore.shared.ai
    }
}
