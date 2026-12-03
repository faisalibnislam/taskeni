import Foundation
import UniformTypeIdentifiers
import WebKit

/// Serves the web app bundled in the app (`WebApp`, built by `npm run build:ios-web` from
/// ios-web/) at `taskeni-app://app`, so the app opens instantly and offline and downloads no code
/// (docs/IOS_HYBRID_PLAN.md). Any path that isn't a file gets index.html: the web app reads the
/// path itself (/home, /b/<id>, /signin…).
///
/// The origin must never change after release: the web app's offline store and its queue of
/// unsent edits (IndexedDB) belong to it.
@MainActor
final class AppScheme: NSObject, WKURLSchemeHandler {
    static let scheme = "taskeni-app"
    static let base = URL(string: "taskeni-app://app")!

    /// The bundled files, when this build has them.
    static let root: URL? = {
        guard let url = Bundle.main.url(forResource: "WebApp", withExtension: nil),
              FileManager.default.fileExists(atPath: url.appendingPathComponent("index.html").path) else { return nil }
        return url.standardizedFileURL
    }()

    static var isAvailable: Bool { root != nil }

    func webView(_ webView: WKWebView, start task: any WKURLSchemeTask) {
        guard let url = task.request.url, let root = Self.root else {
            task.didFailWithError(URLError(.fileDoesNotExist))
            return
        }
        let (file, status) = Self.file(for: url, in: root)
        do {
            let data = try Data(contentsOf: file)
            var mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
            if file.pathExtension == "js" || file.pathExtension == "mjs" { mime = "text/javascript" }
            if mime.hasPrefix("text/") || mime.hasSuffix("+xml") || mime == "application/json" { mime += "; charset=utf-8" }
            let headers = [
                "Content-Type": mime,
                "Content-Length": String(data.count),
                // index.html always fresh; hashed assets never change.
                "Cache-Control": file.lastPathComponent == "index.html" ? "no-cache" : "max-age=31536000, immutable",
            ]
            guard let response = HTTPURLResponse(url: url, statusCode: status, httpVersion: "HTTP/1.1", headerFields: headers) else {
                task.didFailWithError(URLError(.badServerResponse))
                return
            }
            task.didReceive(response)
            task.didReceive(data)
            task.didFinish()
        } catch {
            task.didFailWithError(error)
        }
    }

    func webView(_ webView: WKWebView, stop task: any WKURLSchemeTask) {
        // Every request is answered synchronously in `start`; nothing to cancel.
    }

    /// The file for a request: the bundled file at that path, index.html for app routes, or a 404
    /// for a missing file that has an extension (a stale asset name), so it never loads as HTML.
    nonisolated static func file(for url: URL, in root: URL) -> (URL, Int) {
        let path = url.path.removingPercentEncoding ?? url.path
        let index = root.appendingPathComponent("index.html")
        guard path != "/", !path.isEmpty else { return (index, 200) }
        let candidate = root.appendingPathComponent(String(path.drop(while: { $0 == "/" }))).standardizedFileURL
        var isDir: ObjCBool = false
        // Only inside the bundle (no ../ escapes).
        if candidate.path.hasPrefix(root.path + "/"),
           FileManager.default.fileExists(atPath: candidate.path, isDirectory: &isDir), !isDir.boolValue {
            return (candidate, 200)
        }
        if !(path as NSString).pathExtension.isEmpty { return (root.appendingPathComponent("offline.html"), 404) }
        return (index, 200)
    }
}
