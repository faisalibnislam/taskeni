import SwiftUI
import TaskeniKit

/// What Keni AI found, as points that link to their tasks (`ai:catchUpHome`, `ai:activityRecap`).
struct KeniPoints: Equatable {
    struct Point: Equatable { let text: String; let tasks: [String] }
    let points: [Point]

    init(_ v: JSONValue, refs: String) {
        points = v["points"].array.map { Point(text: $0["text"].string ?? "", tasks: $0[refs].array.compactMap(\.string)) }
    }
}

/// The points as a bulleted list; each ends with up to four task keys that open the task.
struct KeniPointsList: View {
    let result: KeniPoints
    let ink: Color
    let open: (String) -> Void
    @Environment(Engine.self) private var engine

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(result.points.indices, id: \.self) { i in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("•").frame(width: 12, alignment: .trailing).accessibilityHidden(true)
                    Text(line(result.points[i])).fixedSize(horizontal: false, vertical: true)
                }
                .workControl(.bodySm).foregroundStyle(TK.textPrimary)
            }
        }
        .environment(\.openURL, OpenURLAction { url in
            guard url.scheme == "task" else { return .systemAction }
            open(url.lastPathComponent)
            return .handled
        })
    }

    private func line(_ p: KeniPoints.Point) -> AttributedString {
        var out = AttributedString(p.text)
        for id in p.tasks.prefix(4) {
            guard let t = engine.state.tasks[id], let url = URL(string: "task://open/" + (id.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? id)) else { continue }
            var key = AttributedString(t.string("key"))
            key.link = url
            key.foregroundColor = ink
            key.underlineStyle = .single
            key.font = .custom("Geist-Regular", size: 12, relativeTo: .footnote)
            out += AttributedString("  ") + key
        }
        return out
    }
}

/// "Catch me up" (HomeExtras.jsx `CatchUpButton`): asks Keni AI what changed on my boards since I
/// was last on Home and shows the answer in a dialog. Only while Keni AI is on for the workspace.
struct CatchUpButton: View {
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(Toasts.self) private var toasts
    @State private var on = false
    @State private var shown = false
    @State private var busy = false
    @State private var result: KeniPoints?
    @State private var since: Double?

    var body: some View {
        // A stack, so it's there to ask while the button isn't.
        ZStack {
            if on {
                TKButton(busy ? "Keni AI is reading…" : "Catch me up", icon: "keni-ai", variant: .keni, size: .sm) {
                    shown = true
                    if result == nil { run() }
                }
                .disabled(busy)
                .accessibilityHint(Text("What changed on your boards since " + sinceText))
            }
        }
        .task(id: engine.state.currentWorkspaceId) { for await now in engine.workKeniOn() { on = now } }
        .onAppear {
            guard since == nil else { return }
            let last = engine.state.prefs.num("lastHomeAt") ?? 0
            since = last > 0 ? last : Clock.nowMs - 3 * 86_400_000
        }
        .sheet(isPresented: $shown) { dialog }
    }

    /// "Mon 9:41 AM".
    private var sinceText: String {
        WorkText.plain(Date(timeIntervalSince1970: (since ?? Clock.nowMs) / 1000).formatted(.dateTime.weekday(.abbreviated).hour().minute()))
    }

    private var dialog: some View {
        TKDialog("Catch me up", large: true) {
            if let result {
                HStack(spacing: 8) {
                    TKIcon("keni-ai", size: 14)
                    Text("What changed since " + sinceText).workFont(.labelSm).foregroundStyle(TK.textSecondary)
                }
                .padding(.bottom, 8)
                if result.points.isEmpty {
                    Text("Nothing new since then.").workFont(.bodySm).foregroundStyle(TK.textSecondary)
                } else {
                    KeniPointsList(result: result, ink: TK.textTertiary) { id in shown = false; router.openTask(id, engine) }
                }
                HStack {
                    Spacer()
                    TKButton(busy ? "Refreshing…" : "Refresh", icon: "keni-ai", variant: .subtle, size: .sm, action: run).disabled(busy)
                }
                .padding(.top, 16)
            } else {
                HStack(spacing: 8) {
                    WorkSpinner()
                    Text("Keni AI is reading what changed since \(sinceText)…").workFont(.bodySm).foregroundStyle(TK.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
            }
        }
    }

    private func run() {
        guard !busy, let ws = engine.state.currentWorkspaceId else { return }
        busy = true
        Task {
            defer { busy = false }
            do {
                if engine.isDemo { throw KitClient.Failure.function(Engine.demoNote) }
                result = KeniPoints(try await engine.action("ai:catchUpHome", ["wsId": .string(ws), "since": .number(since ?? 0)]), refs: "taskIds")
            } catch {
                // Nothing to show: the dialog goes and the toast says why (no credits, offline, …).
                if result == nil { shown = false }
                toasts.push(Toast(tone: .error, title: "Couldn't catch you up", description: WorkText.error(error)))
            }
        }
    }
}
