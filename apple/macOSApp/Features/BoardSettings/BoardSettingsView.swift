import SwiftUI
import TaskeniKit

/// The pages of a board's settings, in the page's source list.
enum BoardSettingsPage: String, CaseIterable, Identifiable, Hashable {
    case general, lists, labels, fields, templates, guide
    case members, sharing, requestForm, email, votes
    case automations
    case archived, data

    var id: String { rawValue }

    var title: String {
        switch self {
        case .general: String(localized: "General")
        case .lists: String(localized: "Lists")
        case .labels: String(localized: "Labels")
        case .fields: String(localized: "Custom Fields")
        case .templates: String(localized: "Task Templates")
        case .guide: String(localized: "Guide")
        case .members: String(localized: "Members")
        case .sharing: String(localized: "Client Links")
        case .requestForm: String(localized: "Request Form")
        case .email: String(localized: "Email to This Board")
        case .votes: String(localized: "Votes")
        case .automations: String(localized: "Automations")
        case .archived: String(localized: "Archived Items")
        case .data: String(localized: "Import & Export")
        }
    }

    var icon: String {
        switch self {
        case .general: "settings"
        case .lists: "columns-3"
        case .labels: "tag"
        case .fields: "sliders-horizontal"
        case .templates: "layout-grid"
        case .guide: "book-open"
        case .members: "users"
        case .sharing: "share-2"
        case .requestForm: "file-text"
        case .email: "mail"
        case .votes: "thumbs-up"
        case .automations: "zap"
        case .archived: "archive"
        case .data: "database"
        }
    }

    /// The tile's colour beside the page's name (the same tones as Workspace Settings).
    var tone: String {
        switch self {
        case .general: "gray"
        case .lists: "blue"
        case .labels: "pink"
        case .fields: "lavender"
        case .templates: "yellow"
        case .guide: "green"
        case .members: "blue"
        case .sharing: "peach"
        case .requestForm: "green"
        case .email: "red"
        case .votes: "yellow"
        case .automations: "pink"
        case .archived: "gray"
        case .data: "blue"
        }
    }

    /// The source list's groups.
    static let groups: [(title: String, pages: [BoardSettingsPage])] = [
        (String(localized: "Board"), [.general, .lists, .labels, .fields, .templates, .guide]),
        (String(localized: "People"), [.members, .sharing, .requestForm, .email, .votes]),
        (String(localized: "Workflow"), [.automations]),
        (String(localized: "Data"), [.archived, .data]),
    ]

    /// Pages a guest can't use (the server refuses their changes too).
    var hiddenFromGuests: Bool { [.sharing, .requestForm, .email, .votes, .automations].contains(self) }
}

/// A board's settings, pushed onto the content column from the board's ⋯ menu (Board Settings…).
/// System Settings' shape: a source list of pages beside the page, each a grouped form. Changes save
/// as they're made; text fields save when they lose focus or on Return.
struct BoardSettingsView: View {
    let boardId: String
    @State private var page: BoardSettingsPage = Self.launchPage
    @ScaledMetric(relativeTo: .body) private var listWidth: CGFloat = 204

    private var model: BoardSettingsModel { .shared }

    var body: some View {
        Group {
            if let b = model.board(boardId) {
                HStack(spacing: 0) {
                    sourceList(b)
                        .frame(width: min(listWidth, 340))
                    Divider()
                    detail(b)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                }
                .navigationTitle(page.title)
                .navigationSubtitle(String(localized: "\(b.name) Settings"))
            } else if model.loaded {
                EmptyState(String(localized: "Board Not Found"), icon: "columns-3",
                           message: model.loadError ?? String(localized: "It may have been deleted, or you no longer have access."))
                    .navigationTitle("Board Settings")
            } else {
                ProgressView().controlSize(.large)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .navigationTitle("Board Settings")
            }
        }
        .background(Palette.background)
        .task { await model.load() }
        .environment(\.boardSettingsPage, $page)
    }

    private func sourceList(_ b: BoardRecord) -> some View {
        List(selection: Binding(get: { page }, set: { if let p = $0 { page = p } })) {
            HStack(spacing: 10) {
                BoardTile(id: b.id, icon: b.icon, color: BoardStyle.hex(nil, key: b.color, id: b.id), size: 30)
                VStack(alignment: .leading, spacing: 1) {
                    Text(b.name).font(.body.weight(.semibold)).foregroundStyle(Palette.ink).lineLimit(2)
                    Text(b.isPrivate ? "Private board" : "Visible to the workspace")
                        .font(.subheadline).foregroundStyle(Palette.secondary)
                }
            }
            .padding(.vertical, 6)
            .selectionDisabled()
            .accessibilityElement(children: .combine)
            ForEach(BoardSettingsPage.groups, id: \.title) { group in
                let pages = group.pages.filter { !(model.isGuest && $0.hiddenFromGuests) }
                if !pages.isEmpty {
                    Section(group.title) {
                        ForEach(pages) { p in
                            SettingsRowLabel(p.title, icon: p.icon, tone: p.tone)
                                .tag(p)
                                .accessibilityIdentifier("boardsettings.page.\(p.rawValue)")
                        }
                    }
                }
            }
        }
        .listStyle(.sidebar)
        .scrollContentBackground(.hidden)
        .background(Palette.surface.opacity(0.5))
        .accessibilityLabel("Settings pages")
        .accessibilityIdentifier("boardsettings.pages")
    }

    @ViewBuilder
    private func detail(_ b: BoardRecord) -> some View {
        switch page {
        case .general: BoardGeneralPage(boardId: boardId)
        case .lists: BoardListsPage(boardId: boardId)
        case .labels: BoardLabelsPage(boardId: boardId)
        case .fields: BoardFieldsPage(boardId: boardId)
        case .templates: BoardTemplatesPage(boardId: boardId)
        case .guide: BoardGuidePage(boardId: boardId)
        case .members: BoardMembersPage(boardId: boardId)
        case .sharing: BoardSettingsForm { BoardShareLinksSections(boardId: boardId) }
        case .requestForm: BoardSettingsForm { BoardRequestFormSections(boardId: boardId) }
        case .email: BoardEmailPage(boardId: boardId)
        case .votes: BoardVotesPage(boardId: boardId)
        case .automations: BoardAutomationsPage(boardId: boardId)
        case .archived: BoardArchivedPage(boardId: boardId)
        case .data: BoardDataPage(boardId: boardId)
        }
    }

    /// `--boardsettings-page <page>` (Debug): opens a page for tests and screenshots, such as
    /// `--section boardsettings --boardsettings-page automations`.
    private static var launchPage: BoardSettingsPage {
        #if DEBUG
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--boardsettings-page"), i + 1 < args.count, let p = BoardSettingsPage(rawValue: args[i + 1]) { return p }
        #endif
        return .general
    }
}

extension EnvironmentValues {
    /// The settings page showing, so a page can send the reader to another one.
    @Entry var boardSettingsPage: Binding<BoardSettingsPage>? = nil
}

// MARK: - Shared parts

/// A settings page: a grouped form on Taskeni's background.
struct BoardSettingsForm<Content: View>: View {
    @ViewBuilder var content: Content

    var body: some View {
        Form { content }
            .formStyle(.grouped)
            .groupedPage()
    }
}

/// A row's title with its Lucide icon.
struct BoardSettingsLabel: View {
    let title: String
    let icon: String

    init(_ title: String, icon: String) {
        self.title = title
        self.icon = icon
    }

    var body: some View {
        Label {
            Text(title)
        } icon: {
            Icon(icon, size: 15).foregroundStyle(Palette.secondary)
        }
    }
}

/// A short explanatory line in a form.
struct BoardSettingsNote: View {
    let text: String
    var tone: Color = Palette.secondary

    init(_ text: String, tone: Color = Palette.secondary) {
        self.text = text
        self.tone = tone
    }

    var body: some View {
        Text(text)
            .font(.callout)
            .foregroundStyle(tone)
            .fixedSize(horizontal: false, vertical: true)
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// A small capsule tag ("Guest", "Creator", "Limit 4").
struct BoardSettingsTag: View {
    let text: String
    var tone: String = "gray"

    var body: some View {
        let t = Tone.of(tone)
        Text(text)
            .font(.subheadline.weight(.medium))
            .foregroundStyle(t.ink)
            .padding(.horizontal, 6)
            .padding(.vertical, 1)
            .background(t.fill, in: Capsule())
    }
}

/// Runs a write and shows its error in the page's alert.
@MainActor
func boardSettingsRun(_ message: Binding<String?>, _ work: @escaping @MainActor () async throws -> Void) {
    Task {
        do { try await work() } catch { message.wrappedValue = errorText(error) }
    }
}
