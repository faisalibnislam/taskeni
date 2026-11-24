import Observation
import SwiftUI
import TaskeniKit

/// Starring a board, everywhere it's offered (Boards, a board's More menu, its settings): the
/// star shows at once, is saved through `BoardAdmin`, and comes back off if saving fails.
@MainActor
@Observable
final class BoardsStars {
    static let shared = BoardsStars()

    /// Stars set here that Home hasn't caught up with yet.
    private(set) var overrides: [String: Bool] = [:]

    func isStarred(_ id: String, default value: Bool) -> Bool { overrides[id] ?? value }

    func set(_ id: String, _ on: Bool) {
        Haptics.select()
        Motion.perform(Motion.snappy) { overrides[id] = on }
        let app = AppState.shared
        app.toast = ToastMessage(text: on ? String(localized: "Starred") : String(localized: "Unstarred"), icon: "star")
        #if DEBUG
        if app.isDemo { return }
        #endif
        Task {
            do {
                try await BoardAdmin.shared.setStarred(id, on)
                await app.refreshHome()
                // Home now says the same; let it speak for the board again.
                if app.home?.boards.first(where: { $0.id == id })?.starred == on, overrides[id] == on { overrides[id] = nil }
            } catch {
                Motion.perform(Motion.snappy) { overrides[id] = !on }
                Haptics.warning()
                app.toast = ToastMessage(text: String(localized: "Couldn't change the star. \(app.message(for: error))"), isError: true)
            }
        }
    }
}
