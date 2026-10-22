import Foundation

/// "Continue with Google" in the apps. Google refuses sign-in inside web views, so when the web app
/// starts an OAuth sign-in (a main-frame navigation to the backend's `/api/auth/signin/<provider>`),
/// the app runs it in a browser instead (Mac: the default browser; iPhone/iPad: the system sign-in
/// sheet), through Taskeni's own start page (`/oauth/start`, which forwards only to the backend).
/// After Google, the browser lands on `/oauth/done`, which opens
/// `taskeni://auth-callback?path=<page>&code=<code>`; the app loads that page again with `?code=`
/// and the web app finishes the sign-in with the verifier it kept (the code alone is useless).
public enum OAuthHandoff {
    public static let callbackScheme = "taskeni"
    public static let callbackHost = "auth-callback"

    /// True for the backend URL that starts an OAuth sign-in.
    public static func isStart(_ url: URL) -> Bool {
        url.path.hasPrefix("/api/auth/signin/")
    }

    /// True for `taskeni://auth-callback…`.
    public static func isCallback(_ url: URL) -> Bool {
        url.scheme == callbackScheme && url.host == callbackHost
    }

    /// `appURL/oauth/start?u=<backend URL>`, the page the browser opens first.
    public static func startURL(for backendURL: URL, appURL: URL) -> URL {
        var start = URLComponents(url: appURL, resolvingAgainstBaseURL: false)
        start?.path = "/oauth/start"
        // Encoded strictly (& = ? / :), so the whole backend address stays one parameter.
        start?.percentEncodedQuery = "u=" + (backendURL.absoluteString.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "")
        return start?.url ?? backendURL
    }

    /// The app page to load with the code, from a callback URL (same origin as `appURL` only).
    /// Nil if the callback has no usable code.
    public static func returnURL(from callback: URL, appURL: URL) -> URL? {
        guard isCallback(callback),
              let comps = URLComponents(url: callback, resolvingAgainstBaseURL: false),
              let code = comps.queryItems?.first(where: { $0.name == "code" })?.value, !code.isEmpty else { return nil }
        var path = comps.queryItems?.first(where: { $0.name == "path" })?.value ?? "/signin"
        if !path.hasPrefix("/") || path.hasPrefix("//") { path = "/signin" }
        guard var target = URLComponents(url: appURL, resolvingAgainstBaseURL: false), let page = URLComponents(string: path) else { return nil }
        target.path = page.path
        target.queryItems = (page.queryItems ?? []).filter { $0.name != "code" } + [URLQueryItem(name: "code", value: code)]
        return target.url
    }
}
