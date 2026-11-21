import AuthenticationServices
import SwiftUI
import TaskeniKit

/// A value to copy (a URL, a secret, a command): shown in full, selectable, with a Copy button.
struct IntegrationCopyRow: View {
    let label: String
    let value: String
    var monospaced = true
    @State private var copied = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(label).font(TK.Font.secondaryMedium).foregroundStyle(Theme.ink2)
                Spacer()
                Button {
                    Clipboard.copy(value)
                    Haptics.success()
                    withAnimation(.tkGlyphSwap) { copied = true }
                    Task {
                        try? await Task.sleep(for: .seconds(1.6))
                        withAnimation(.tkGlyphSwap) { copied = false }
                    }
                } label: {
                    HStack(spacing: 8) {
                        // The copy glyph gives way to a check, and back, instead of a hard cut.
                        ZStack {
                            if copied {
                                TKIcon(TKIconLibrary.lucide("check", fallback: "circle"), size: 15)
                                    .transition(.tkGlyphSwap(reduceMotion: reduceMotion))
                            } else {
                                TKIcon(TKIconLibrary.lucide("copy", fallback: "circle"), size: 15)
                                    .transition(.tkGlyphSwap(reduceMotion: reduceMotion))
                            }
                        }
                        Text(copied ? "Copied" : "Copy")
                    }
                    .font(TK.Font.secondaryMedium)
                }
                .buttonStyle(.borderless)
                .accessibilityLabel(copied ? "Copied" : "Copy \(label)")
            }
            Text(value)
                .font(monospaced ? .footnote.monospaced() : TK.Font.secondary)
                .foregroundStyle(Theme.ink)
                .textSelection(.enabled)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.vertical, 2)
    }
}

extension Animation {
    /// A glyph swapping for another (copy → check, star → filled star): quick, no bounce.
    static let tkGlyphSwap = Animation.spring(duration: 0.3, bounce: 0)
}

extension AnyTransition {
    /// The incoming glyph grows from a quarter size out of a blur while the old one shrinks into
    /// it. Reduce Motion keeps only the crossfade.
    static func tkGlyphSwap(reduceMotion: Bool) -> AnyTransition {
        if reduceMotion { return .opacity }
        return .scale(scale: 0.25)
            .combined(with: .opacity)
            .combined(with: .modifier(active: GlyphBlur(radius: 4), identity: GlyphBlur(radius: 0)))
    }
}

private struct GlyphBlur: ViewModifier {
    let radius: CGFloat
    func body(content: Content) -> some View { content.blur(radius: radius) }
}

/// Numbered setup steps.
struct IntegrationSteps: View {
    let steps: [String]

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            ForEach(Array(steps.enumerated()), id: \.element) { i, step in
                HStack(alignment: .firstTextBaseline, spacing: 8) {
                    Text("\(i + 1).").font(TK.Font.secondaryMedium.monospacedDigit()).foregroundStyle(Theme.ink3)
                    Text(.init(step)).font(TK.Font.secondary).foregroundStyle(Theme.ink2).fixedSize(horizontal: false, vertical: true)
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
            .font(TK.Font.label)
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
        MainActor.assumeIsolated { Platform.keyWindow() }
    }
}
