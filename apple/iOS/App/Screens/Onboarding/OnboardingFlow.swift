import SwiftUI
import TaskeniKit

/// Setting up a new account (generated/Onboarding.jsx + `onboardVM`): who you are, the workspace, the
/// team, the first board.
///
/// The first two steps happen before this device is linked (there's no workspace to link to yet), on the
/// sign-in session. Creating the workspace links the device; steps three and four then run on the app's
/// data, which remembers the step (`users.onboarding`), so closing the app or finishing on the web works.
struct OnboardingFlow: View {
    let model: AppModel
    let engine: Engine?
    @State private var step: Int
    @State private var name: String
    @State private var title: String
    @State private var workspace: String
    @State private var invites = ""
    @State private var template = "blank"
    @State private var board = "Blank board"
    @State private var boardEdited = false
    @State private var error = ""
    @State private var busy = false
    @State private var choosing = false
    @State private var toasts = Toasts()
    /// The app's own toasts, for the welcome once set-up is over.
    @Environment(Toasts.self) private var appToasts: Toasts?

    /// Before the device is linked: steps one and two.
    init(model: AppModel, name: String) {
        self.model = model
        engine = nil
        _step = State(initialValue: 1)
        _name = State(initialValue: name)
        _title = State(initialValue: "")
        _workspace = State(initialValue: Self.teamName(name))
    }

    /// In the app: the step the account is on.
    init(model: AppModel, engine: Engine) {
        self.model = model
        self.engine = engine
        let me = engine.state.me
        _step = State(initialValue: Self.currentStep(engine.state) ?? 3)
        _name = State(initialValue: me.string("name"))
        _title = State(initialValue: me.string("title"))
        _workspace = State(initialValue: Self.teamName(me.string("name")))
    }

    static func teamName(_ name: String) -> String { (name.split(separator: " ").first.map(String.init) ?? "My") + "'s team" }

    /// Set-up still to do. Someone still on step one or two who is already in a workspace joined it by
    /// invitation: there's nothing to set up (`boot`).
    nonisolated static func currentStep(_ s: AppState) -> Int? {
        #if DEBUG
        if let n = debugStep { return n }
        #endif
        guard case .object = s.onboarding, let n = s.onboarding["step"].int, n >= 3, s.workspace != nil else { return nil }
        return min(n, 4)
    }

    @MainActor static func isNeeded(_ engine: Engine) -> Bool { currentStep(engine.state) != nil }

    #if DEBUG
    /// `-demo -onboarding 3`: looks at a step on the sample workspace.
    nonisolated(unsafe) static var debugStep: Int? = {
        let a = ProcessInfo.processInfo.arguments
        guard a.contains("-demo"), let i = a.firstIndex(of: "-onboarding"), a.indices.contains(i + 1) else { return nil }
        return Int(a[i + 1])
    }()
    #endif

    var body: some View {
        ScrollView {
            VStack(spacing: 28) {
                TaskeniLogo()
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 12) {
                        HStack(spacing: 8) {
                            ForEach(1...4, id: \.self) { n in RoundedRectangle(cornerRadius: 2).fill(n <= step ? TK.textPrimary : TK.surfaceActive).frame(height: 4) }
                        }
                        SettingsMeta("Step \(step) of 4")
                    }
                    .accessibilityElement(children: .combine)
                    card
                }
                .frame(maxWidth: 560)
                if engine == nil {
                    TKButton("Use a different account", variant: .subtle, size: .sm) { Task { await model.signOut() } }.disabled(busy)
                }
            }
            .padding(.horizontal, 20).padding(.top, 48).padding(.bottom, 60)
            .frame(maxWidth: .infinity)
        }
        .scrollDismissesKeyboard(.interactively)
        .background(TK.surfacePage.ignoresSafeArea())
        .overlay(alignment: .bottom) { ToastStack(toasts: toasts).padding(.bottom, 24) }
        .fileImporter(isPresented: $choosing, allowedContentTypes: [.json]) { result in
            switch result {
            case .success(let url): importTrello(url)
            case .failure(let e): error = e.localizedDescription
            }
        }
    }

    private var words: (title: String, subtitle: String, next: String) {
        switch step {
        case 1: ("Tell your team who you are", "Shown on cards, comments and mentions.", "Continue")
        case 2: ("Create your workspace", "Where your team, boards and tasks live.", "Create workspace")
        case 3: ("Invite your team", "Separate addresses with commas or new lines.", "Send invitations")
        default: ("Start your first board", "Pick a starting point.", "Create board and finish")
        }
    }

    private var card: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(words.title).tkFont(TKType.h2.with(tracking: -0.055)).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
            Text(words.subtitle).tkFont(.bodySm).foregroundStyle(TK.textSecondary).padding(.top, 8).padding(.bottom, 24)
            if !error.isEmpty {
                Text(error).tkFont(.bodySm).foregroundStyle(TK.textDanger).fixedSize(horizontal: false, vertical: true)
                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                    .background(TK.surfaceDangerSubtle, in: .rect(cornerRadius: 5)).padding(.bottom, 16)
            }
            VStack(alignment: .leading, spacing: 16) {
                fields
                buttons.padding(.top, 8)
            }
        }
        .padding(32).frame(maxWidth: .infinity, alignment: .leading)
        .tkCard()
        .animation(TKMotion.fast, value: step)
    }

    @ViewBuilder private var fields: some View {
        switch step {
        case 1:
            TKInput("Full name", placeholder: "Alex Morgan", text: $name, kind: .name)
            TKInput("Job title", placeholder: "Product designer", text: $title, hint: "Optional.", onSubmit: next)
        case 2:
            TKInput("Workspace name", placeholder: "Acme design team", text: $workspace, onSubmit: next)
        case 3:
            TKTextArea("Email addresses", placeholder: "sam@company.com, lee@company.com", text: $invites, rows: 4)
                .keyboardType(.emailAddress).textInputAutocapitalization(.never).autocorrectionDisabled()
        default:
            LazyVGrid(columns: [GridItem(.adaptive(minimum: 220), spacing: 8)], spacing: 8) {
                ForEach(BoardTemplate.all, id: \.id) { t in
                    let on = t.id == template
                    choice(t.name, t.description, border: on ? TK.accent : TK.borderSubtle, fill: on ? TK.surfaceAccentSubtle : TK.surfaceDefault) {
                        template = t.id
                        if !boardEdited { board = t.name }
                    }
                    .accessibilityAddTraits(on ? .isSelected : [])
                }
                choice("Import from Trello", "Bring a board over from its JSON export (board menu → Print, export and share → Export as JSON).",
                       border: TK.borderDefault, fill: .clear, dashed: true) { error = ""; choosing = true }
            }
            TKInput("Board name", placeholder: "Product launch", text: Binding(get: { board }, set: { v in if v != board { board = v; boardEdited = true } }), onSubmit: next)
        }
    }

    private func choice(_ title: String, _ note: String, border: Color, fill: Color, dashed: Bool = false, _ pick: @escaping () -> Void) -> some View {
        Button(action: pick) {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                SettingsMeta(note, color: TK.textSecondary)
            }
            .multilineTextAlignment(.leading)
            .padding(.horizontal, 16).padding(.vertical, 12).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .background(fill, in: .rect(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(border, style: StrokeStyle(lineWidth: 1.5, dash: dashed ? [4, 3] : [])))
            .contentShape(.rect)
        }
        .buttonStyle(.plain)
    }

    private var buttons: some View {
        ViewThatFits(in: .horizontal) {
            HStack(spacing: 8) { back; Spacer(minLength: 0); skip; forward }
            VStack(alignment: .trailing, spacing: 12) { forward; skip; back }.frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    @ViewBuilder private var back: some View {
        if step == 2 || step == 4 { TKButton("Back", icon: "arrow-left", variant: .subtle) { go(step - 1) }.disabled(busy) }
    }
    @ViewBuilder private var skip: some View {
        if step == 3 { TKButton("Skip for now", variant: .subtle) { go(4) } }
    }
    private var forward: some View { TKButton(words.next, variant: .primary, loading: busy, action: next) }

    // MARK: steps

    private func go(_ n: Int) {
        error = ""
        step = n
        // Steps three and four are remembered with the account.
        if n >= 3, let engine { engine.edit { $0.onboarding = ["step": .num(n)] } }
    }

    private func next() {
        guard !busy else { return }
        error = ""
        switch step {
        case 1:
            guard !clean(name).isEmpty else { error = "Add your name."; return }
            go(2)
        case 2:
            guard !clean(workspace).isEmpty else { error = "Give the workspace a name."; return }
            if engine != nil { go(3) } else { createWorkspace() }
        case 3:
            let (emails, bad) = Engine.parseEmails(invites, spaces: true)
            guard bad.isEmpty else { error = "Check these addresses: " + bad.joined(separator: ", "); return }
            engine?.invite(emails, role: "member")
            if !emails.isEmpty { toasts.push(Toast(tone: .success, title: "\(emails.count) \(emails.count == 1 ? "invitation" : "invitations") sent")) }
            go(4)
        default:
            guard let engine, let t = BoardTemplate.all.first(where: { $0.id == template }) ?? BoardTemplate.all.first else { return }
            let look = Engine.autoBoardLook(engine.state)
            let id = engine.buildBoard(name: clean(board).isEmpty ? t.name : clean(board), template: t, icon: t.icon, color: look.color,
                                       visibility: engine.state.workspace?.str("defaultVisibility") ?? "workspace")
            finish(on: id)
        }
    }

    private func clean(_ s: String) -> String { s.trimmingCharacters(in: .whitespacesAndNewlines) }

    /// Saves who I am, makes the workspace and links this device to it; the app then opens on step three.
    private func createWorkspace() {
        busy = true
        let (n, t, w) = (clean(name), clean(title), clean(workspace))
        Task {
            do {
                let id = UID.make("ws")
                let auth = model.auth
                try await AppModel.withTimeout {
                    let me = try await auth.run("query", "app:bootstrap")["userId"].string ?? ""
                    try await auth.run("mutation", "sync:apply", ["ops": .array(Self.newWorkspaceOps(me: me, name: n, title: t, workspace: id, called: w).map(\.json))])
                }
                try await model.link(id)
            } catch { self.error = AuthFlow.message(for: error, step: .signup) }
            busy = false
        }
    }

    nonisolated static func newWorkspaceOps(me: String, name: String, title: String, workspace id: String, called w: String, zone: String = TimeZone.current.identifier) -> [SyncOp] {
        [.put("workspaces", id, ["name": .string(w), "icon": .string(String(w.prefix(1)).uppercased()), "timezone": .string(zone), "defaultVisibility": "workspace"]),
         .put("users", me, ["name": .string(name), "title": .string(title), "currentWorkspaceId": .string(id), "onboarding": ["step": 3]])]
    }

    private func importTrello(_ url: URL) {
        guard let engine else { return }
        do {
            guard let data = PickedFile.data(url), let o = engine.importOptions() else { throw BoardImport.Problem("The file couldn’t be opened.") }
            let x = try BoardImport.trello(BoardImport.json(data) ?? .null, o)
            engine.add(x, freshLook: true)
            finish(on: x.boards[0].id)
        } catch { self.error = "Couldn't import \(url.lastPathComponent). " + Engine.errorText(error) }
    }

    private func finish(on board: String) {
        #if DEBUG
        Self.debugStep = nil
        #endif
        model.pending = .path("/b/" + board)
        engine?.edit { $0.onboarding = .null }
        appToasts?.push(Toast(tone: .success, title: "Welcome to Taskeni"))
    }
}

/// The Taskeni mark and name over the sign-in and set-up cards.
struct TaskeniLogo: View {
    var body: some View {
        HStack(spacing: 6) {
            Image("TaskeniMark").resizable().frame(width: 32, height: 32)
            Image("TaskeniWordmark").resizable().renderingMode(.template).scaledToFit().frame(width: 81, height: 19).foregroundStyle(TK.textPrimary)
        }
        .accessibilityElement(children: .ignore).accessibilityLabel(Text(verbatim: "Taskeni"))
    }
}
