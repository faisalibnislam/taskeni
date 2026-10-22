import AuthenticationServices
import SwiftUI
import TaskeniKit

/// A value to copy (a URL, a secret, a command): shown in full, selectable, with a Copy button.
struct IntegrationCopyRow: View {
    let label: String
    let value: String
    var monospaced = true
    @State private var copied = false

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(label).font(.footnote.weight(.semibold)).foregroundStyle(Theme.ink2)
                Spacer()
                Button {
                    UIPasteboard.general.string = value
                    Haptics.success()
                    withAnimation(.snappy) { copied = true }
                    Task {
                        try? await Task.sleep(for: .seconds(1.6))
                        withAnimation(.snappy) { copied = false }
                    }
                } label: {
                    Label(copied ? "Copied" : "Copy", systemImage: copied ? "checkmark" : "doc.on.doc")
                        .font(.footnote.weight(.semibold))
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(copied ? "Copied" : "Copy \(label)")
            }
            Text(value)
                .font(monospaced ? .footnote.monospaced() : .footnote)
                .foregroundStyle(Theme.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }
}

/// Numbered setup steps.
struct IntegrationSteps: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(steps.enumerated()), id: \.offset) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(i + 1).").font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(Theme.ink3)
                    Text(.init(step)).font(.footnote).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(.vertical, 2)
    }
}

/// A small coloured status chip ("Connected", "Read & write", "failed").
struct IntegrationTag: View {
    let text: String
    var tone: String = "gray"

    var body: some View {
        let t = Tone.of(tone)
        Text(text)
            .font(.caption.weight(.semibold))
            .foregroundStyle(t.fg)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(t.bg, in: Capsule())
    }
}

enum IntegrationDates {
    /// "3 days ago", or "never" for a missing time (milliseconds since 1970).
    static func relative(_ ms: Double?) -> String {
        guard let ms, ms > 0 else { return "never" }
        return Date(ms: ms).formatted(.relative(presentation: .named))
    }
}

/// Connecting a service (Slack) in the system sign-in sheet. The backend ends the round trip on
/// `taskeni://integration-done?kind=…&result=connected|cancelled|expired|error`, which closes the sheet.
@MainActor
final class IntegrationAuth: NSObject, ASWebAuthenticationPresentationContextProviding {
    static let shared = IntegrationAuth()
    private var session: ASWebAuthenticationSession?

    /// The result word from the callback ("connected", "cancelled", …).
    func run(_ url: URL) async -> String {
        session?.cancel()
        return await withCheckedContinuation { (done: CheckedContinuation<String, Never>) in
            let completion: @Sendable (URL?, (any Error)?) -> Void = { callback, error in
                let result: String
                if let callback, error == nil, callback.scheme == "taskeni", callback.host == "integration-done" {
                    result = URLComponents(url: callback, resolvingAgainstBaseURL: false)?
                        .queryItems?.first { $0.name == "result" }?.value ?? "error"
                } else {
                    result = "cancelled"
                }
                Task { @MainActor in
                    IntegrationAuth.shared.session = nil
                    done.resume(returning: result)
                }
            }
            let s = ASWebAuthenticationSession(url: url, callback: .customScheme("taskeni"), completionHandler: completion)
            s.presentationContextProvider = self
            // Shares Safari's cookies, so a Slack workspace already signed in there is offered.
            s.prefersEphemeralWebBrowserSession = false
            session = s
            if !s.start() {
                session = nil
                done.resume(returning: "error")
            }
        }
    }

    nonisolated func presentationAnchor(for session: ASWebAuthenticationSession) -> ASPresentationAnchor {
        MainActor.assumeIsolated {
            let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
            if let key = scenes.flatMap(\.windows).first(where: \.isKeyWindow) { return key }
            guard let scene = scenes.first else { preconditionFailure("No window scene for the sign-in sheet") }
            return UIWindow(windowScene: scene)
        }
    }
}
