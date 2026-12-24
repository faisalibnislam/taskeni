import Foundation
import Observation
import TaskeniKit
import UIKit
import UniformTypeIdentifiers

/// Files on their way to a task (controller `uploadFiles`/`readInto`). They live here, not in the
/// store, until the server has them, so a fresh snapshot can't drop one that is still uploading.
@MainActor
@Observable
final class TaskUploads {
    static let shared = TaskUploads()
    static let maxBytes = 50 * 1024 * 1024

    struct Upload: Identifiable, Equatable {
        let id: String
        let taskId: String
        let name: String
        let mime: String
        let size: Int
        let file: URL
        let at: Double
        var progress: Double? = 5
        var error: String?
    }

    private(set) var items: [Upload] = []
    /// Local copies of files sent from this device, shown until the server's address arrives.
    private(set) var local: [String: URL] = [:]

    func of(_ task: String) -> [Upload] { items.filter { $0.taskId == task } }

    /// A folder of the app's own for files being attached.
    nonisolated static func scratch(_ name: String) throws -> URL {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("uploads/" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let safe = name.replacingOccurrences(of: "/", with: "-")
        return dir.appendingPathComponent(safe.isEmpty ? "File" : safe)
    }

    static func screenshotName(_ now: Date = Date()) -> String {
        let c = Calendar.current.dateComponents([.hour, .minute, .second], from: now)
        return "Screenshot \(T.toISO(now)) at \(T.pad(c.hour ?? 0)).\(T.pad(c.minute ?? 0)).\(T.pad(c.second ?? 0)).png"
    }

    /// Attaches a file already copied into the app's own folder.
    func add(_ file: URL, to task: String, engine: Engine, toasts: Toasts) {
        let size = (try? file.resourceValues(forKeys: [.fileSizeKey]))?.fileSize ?? 0
        let mime = UTType(filenameExtension: file.pathExtension)?.preferredMIMEType ?? "application/octet-stream"
        let u = Upload(id: UID.make("f"), taskId: task, name: file.lastPathComponent, mime: mime, size: size, file: file, at: Clock.nowMs)
        items.append(u)
        start(u.id, engine: engine, toasts: toasts)
    }

    func add(_ image: UIImage, to task: String, name: String = TaskUploads.screenshotName(), engine: Engine, toasts: Toasts) {
        let jpeg = name.hasSuffix(".jpg")
        guard let data = jpeg ? image.jpegData(compressionQuality: 0.9) : image.pngData(), let file = try? Self.scratch(name), (try? data.write(to: file)) != nil else {
            toasts.push(Toast(tone: .error, title: "Couldn’t attach the picture", description: "This device couldn’t save it. Free up some space and try again."))
            return
        }
        add(file, to: task, engine: engine, toasts: toasts)
    }

    func remove(_ id: String) { items.removeAll { $0.id == id } }

    func retry(_ id: String, engine: Engine, toasts: Toasts) { start(id, engine: engine, toasts: toasts) }

    private func set(_ id: String, _ change: (inout Upload) -> Void) { if let i = items.firstIndex(where: { $0.id == id }) { change(&items[i]) } }

    private func start(_ id: String, engine: Engine, toasts: Toasts) {
        guard let u = items.first(where: { $0.id == id }) else { return }
        if u.size > Self.maxBytes { set(id) { $0.progress = nil; $0.error = "Files can be up to 50 MB." }; return }
        set(id) { $0.progress = 5; $0.error = nil }
        Task {
            do {
                if engine.isDemo { throw TaskDemoNote() }
                guard let address = try await engine.mutation("account:generateUploadUrl").string.flatMap(URL.init(string:)) else { throw Failed("Couldn't upload this file.") }
                let storage = try await Self.send(u.file, mime: u.mime, to: address) { sent in
                    Task { @MainActor in self.set(id) { $0.progress = max(5, (sent * 92).rounded()) } }
                }
                // Removed while it was uploading.
                guard items.contains(where: { $0.id == id }) else { return }
                local[id] = u.file
                engine.edit { s in
                    guard let t = s.tasks[u.taskId] else { return }
                    let a: Doc = ["id": .string(id), "name": .string(u.name), "mime": .string(u.mime), "size": .num(u.size), "uploaderId": .string(s.userId),
                                  "uploadedAt": .number(u.at), "storageId": .string(storage)]
                    TaskOps.patch(&s, u.taskId, ["attachments": .docs(t.docs("attachments") + [a])], log: "attached " + u.name)
                }
                items.removeAll { $0.id == id }
                toasts.push(Toast(tone: .success, title: "Uploaded " + u.name))
            } catch {
                let offline = error is URLError
                set(id) { $0.progress = nil; $0.error = offline ? "Couldn't upload this file. Check your connection and retry." : Engine.message(error) }
            }
        }
    }

    struct Failed: LocalizedError {
        let errorDescription: String?
        init(_ s: String) { errorDescription = s }
    }

    private nonisolated static func send(_ file: URL, mime: String, to address: URL, progress: @escaping @Sendable (Double) -> Void) async throws -> String {
        var req = URLRequest(url: address)
        req.httpMethod = "POST"
        req.setValue(mime, forHTTPHeaderField: "Content-Type")
        let (data, response) = try await URLSession.shared.upload(for: req, fromFile: file, delegate: Progress(progress))
        guard let http = response as? HTTPURLResponse, http.statusCode < 300,
              let id = (try? JSONDecoder().decode(JSONValue.self, from: data))?["storageId"].string else { throw Failed("Couldn't upload this file.") }
        return id
    }

    private final class Progress: NSObject, URLSessionTaskDelegate {
        let tell: @Sendable (Double) -> Void
        init(_ tell: @escaping @Sendable (Double) -> Void) { self.tell = tell }
        func urlSession(_ session: URLSession, task: URLSessionTask, didSendBodyData n: Int64, totalBytesSent: Int64, totalBytesExpectedToSend total: Int64) {
            if total > 0 { tell(Double(totalBytesSent) / Double(total)) }
        }
    }

    // MARK: getting a file back

    /// Where a file's bytes are: this device's copy, or the server's address.
    func source(_ a: Doc) -> URL? {
        if let u = items.first(where: { $0.id == a.id }) { return u.file }
        if let u = local[a.id], FileManager.default.fileExists(atPath: u.path) { return u }
        return a.str("url").flatMap(TKImageStore.url)
    }

    /// The file on this device under its own name, ready to share or save.
    func download(_ a: Doc) async throws -> URL {
        guard let src = source(a) else { throw Failed("The upload may not have finished.") }
        let to = try Self.scratch(a.string("name"))
        if src.isFileURL {
            try FileManager.default.copyItem(at: src, to: to)
        } else {
            let (tmp, response) = try await URLSession.shared.download(from: src)
            if let http = response as? HTTPURLResponse, http.statusCode >= 300 { throw Failed("Couldn’t download this file. Try again.") }
            try FileManager.default.moveItem(at: tmp, to: to)
        }
        return to
    }
}
