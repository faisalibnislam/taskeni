import Foundation
import Observation
import Sparkle

/// Sparkle's updater for SwiftUI: Taskeni › Check for Updates… and the Updates settings
/// (Settings › General). Mirrors the updater's own properties through KVO, so Sparkle's first-run
/// question or a change in another window shows everywhere.
@MainActor
@Observable
final class UpdaterModel {
    static let shared = UpdaterModel()

    let controller: SPUStandardUpdaterController
    private(set) var canCheckForUpdates = false
    private(set) var lastCheck: Date?
    private var observers: [NSKeyValueObservation] = []

    /// Whether this run checks the appcast at all: Debug builds and sample-data runs (UI tests,
    /// screenshots) never contact the feed.
    static var updatesEnabled: Bool {
        #if DEBUG
        false
        #else
        !ProcessInfo.processInfo.arguments.contains("--demo-data")
        #endif
    }

    private init() {
        controller = SPUStandardUpdaterController(startingUpdater: Self.updatesEnabled, updaterDelegate: nil, userDriverDelegate: nil)
        let updater = controller.updater
        canCheckForUpdates = updater.canCheckForUpdates
        lastCheck = updater.lastUpdateCheckDate
        observers = [
            updater.observe(\.canCheckForUpdates, options: [.new]) { [weak self] _, change in
                let can = change.newValue ?? false
                Task { @MainActor in self?.canCheckForUpdates = can }
            },
            updater.observe(\.lastUpdateCheckDate, options: [.new]) { [weak self] _, change in
                let date = change.newValue ?? nil
                Task { @MainActor in self?.lastCheck = date }
            },
            updater.observe(\.automaticallyChecksForUpdates, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.revision += 1 }
            },
            updater.observe(\.automaticallyDownloadsUpdates, options: [.new]) { [weak self] _, _ in
                Task { @MainActor in self?.revision += 1 }
            },
        ]
    }

    /// Bumped when Sparkle changes a setting itself, so views reading the two settings update.
    private var revision = 0

    var updater: SPUUpdater { controller.updater }

    /// Settings › General › Automatically Check for Updates.
    var automaticallyChecks: Bool {
        get { _ = revision; return updater.automaticallyChecksForUpdates }
        set { updater.automaticallyChecksForUpdates = newValue; revision += 1 }
    }

    /// Settings › General › Automatically Download Updates (needs automatic checks).
    var automaticallyDownloads: Bool {
        get { _ = revision; return updater.automaticallyDownloadsUpdates }
        set { updater.automaticallyDownloadsUpdates = newValue; revision += 1 }
    }

    /// Whether Sparkle lets the person turn on automatic downloads (the appcast's settings allow it).
    var allowsAutomaticDownloads: Bool { _ = revision; return updater.allowsAutomaticUpdates }

    func checkForUpdates() {
        guard canCheckForUpdates else { return }
        updater.checkForUpdates()
    }
}
