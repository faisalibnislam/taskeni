import AppKit
import SwiftUI
import TaskeniKit

/// The floating quick-add bar (the global shortcut, File › Quick Add…, the menu bar's Quick Add…):
/// a Spotlight-like Liquid Glass capsule in a non-activating panel a third of the way down the
/// screen with the pointer. Type a task (dates, times, !priority, #labels and @people show as
/// chips), pick the board, Return adds it and closes, ⌘Return adds it and stays open for another,
/// Esc or a click elsewhere closes.
@MainActor
final class QuickAddPanelController: NSObject, NSWindowDelegate {
    let state: AppState
    let composer = MenuQuickAddComposer()
    let bar = FloatingQuickAddModel()
    private var panel: FloatingQuickAddPanel?
    private var hideTask: Task<Void, Never>?

    static let width: CGFloat = 640
    /// Room around the glass for its shadow (the window is clear).
    static let margin: CGFloat = 24

    init(state: AppState) {
        self.state = state
        super.init()
        #if DEBUG
        if ProcessInfo.processInfo.arguments.contains("--quickadd-bar") {
            composer.text = "Write brief tomorrow 3pm !high #design @priya"
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(1500))
                self?.show()
            }
        }
        #endif
    }

    var isShown: Bool { panel?.isVisible == true && bar.shown }

    /// Shows the bar, or closes it when it's open.
    func toggle() {
        if isShown { hide() } else { show() }
    }

    func show() {
        hideTask?.cancel()
        let panel = self.panel ?? makePanel()
        self.panel = panel
        position(panel)
        if composer.resolvedBoardID == nil || !state.boards.contains(where: { $0.id == composer.boardID }) { composer.boardID = nil }
        composer.dismissStatus()
        panel.makeKeyAndOrderFront(nil)
        // The glass materializes once the window is up (in place, so nothing travels).
        Motion.perform(Motion.snappy) { bar.shown = true }
        bar.focusRequest += 1
    }

    /// Hides the bar; what was typed stays for next time (unless it was added).
    func hide() {
        guard let panel, bar.shown else { return }
        Motion.perform(Motion.snappy) { bar.shown = false }
        hideTask?.cancel()
        hideTask = Task { @MainActor in
            // Let the glass dematerialize before the window goes.
            try? await Task.sleep(for: .milliseconds(Motion.reduceMotion ? 160 : 260))
            guard !Task.isCancelled else { return }
            panel.orderOut(nil)
        }
    }

    private func makePanel() -> FloatingQuickAddPanel {
        let size = NSSize(width: Self.width + 2 * Self.margin, height: 200)
        let panel = FloatingQuickAddPanel(contentRect: NSRect(origin: .zero, size: size),
                                          styleMask: [.borderless, .nonactivatingPanel],
                                          backing: .buffered, defer: true)
        panel.isFloatingPanel = true
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .transient, .ignoresCycle]
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false // the glass draws its own
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.isReleasedWhenClosed = false
        panel.delegate = self
        panel.setAccessibilityIdentifier("quickaddbar.window")
        panel.title = String(localized: "Quick Add")
        panel.onCancel = { [weak self] in self?.hide() }

        let root = FloatingQuickAddBar(composer: composer, bar: bar, close: { [weak self] in self?.hide() },
                                       added: { [weak self] key, keepOpen in self?.added(key, keepOpen: keepOpen) })
        let host = NSHostingView(rootView: root)
        host.sizingOptions = [.preferredContentSize]
        panel.contentView = host
        return panel
    }

    /// Centred, a third of the way down the screen with the pointer (where Spotlight sits).
    private func position(_ panel: NSPanel) {
        let mouse = NSEvent.mouseLocation
        let screen = NSScreen.screens.first { NSMouseInRect(mouse, $0.frame, false) } ?? NSScreen.main
        guard let frame = screen?.visibleFrame else { panel.center(); return }
        let width = Self.width + 2 * Self.margin
        let height: CGFloat = 220
        var top = frame.maxY - frame.height * 0.28
        #if DEBUG
        // `--quickadd-bar-offset <points>` (Debug): lower the bar, for screenshots when something
        // else sits mid-screen.
        let args = ProcessInfo.processInfo.arguments
        if let i = args.firstIndex(of: "--quickadd-bar-offset"), i + 1 < args.count, let dy = Double(args[i + 1]) { top -= dy }
        #endif
        panel.setFrame(NSRect(x: frame.midX - width / 2, y: top - height, width: width, height: height), display: false)
    }

    private func added(_ key: String?, keepOpen: Bool) {
        // The bar goes away; a notification says what was made, and clicking it opens the task.
        if let key, !keepOpen, case .added(_, let title, _) = composer.status {
            Notifier.shared.post(.created, title: String(localized: "Added \(key)"), body: "\(title) — \(composer.boardName)",
                                 link: DeepLink.openTask(key).url)
        }
        if !keepOpen {
            Task { @MainActor in
                // Long enough to read "Added TSK-…" in the bar.
                try? await Task.sleep(for: .milliseconds(700))
                self.hide()
            }
        }
    }

    // MARK: NSWindowDelegate

    /// A click elsewhere closes the bar.
    func windowDidResignKey(_ notification: Notification) {
        hide()
    }
}

/// The bar's shown state and focus request (SwiftUI reads both).
@MainActor
@Observable
final class FloatingQuickAddModel {
    var shown = false
    var focusRequest = 0
}

/// A borderless panel that can take keyboard focus without activating Taskeni (like Spotlight).
final class FloatingQuickAddPanel: NSPanel {
    var onCancel: (() -> Void)?
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }
    override func cancelOperation(_ sender: Any?) { onCancel?() }
}

/// The glass capsule: the field, the board pill, then the chips (or what happened) under it.
struct FloatingQuickAddBar: View {
    @Bindable var composer: MenuQuickAddComposer
    @Bindable var bar: FloatingQuickAddModel
    let close: () -> Void
    let added: (String?, Bool) -> Void

    @FocusState private var focused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduce
    @Environment(\.colorSchemeContrast) private var contrast

    private static let fieldHeight: CGFloat = 56

    var body: some View {
        GlassEffectContainer {
            if bar.shown {
                content
                    .frame(width: QuickAddPanelController.width)
                    .glassEffect(.regular, in: RoundedRectangle(cornerRadius: Self.fieldHeight / 2, style: .continuous))
                    // Glass never fades: it materializes in place (Reduce Motion included).
                    .glassEffectTransition(.materialize)
            }
        }
        .padding(QuickAddPanelController.margin)
        .frame(width: QuickAddPanelController.width + 2 * QuickAddPanelController.margin, alignment: .top)
        .fixedSize(horizontal: false, vertical: true)
        .frame(maxHeight: .infinity, alignment: .top)
        .onChange(of: bar.focusRequest) { _, _ in focused = true }
        .onAppear { focused = true }
        .menuBarDebugTypeSize()
        .tint(Palette.accent)
    }

    private var content: some View {
        let parsed = composer.parsed
        let showsDetails = !parsed.tokens.isEmpty || composer.status != .idle && composer.status != .sending
        return VStack(alignment: .leading, spacing: 0) {
            HStack(spacing: 12) {
                Group {
                    if composer.status == .sending {
                        ProgressView().controlSize(.small)
                    } else {
                        Image("Mark")
                            .resizable()
                            .renderingMode(.template)
                            .frame(width: 22, height: 22)
                    }
                }
                .frame(width: 24, height: 24)
                .foregroundStyle(Palette.secondary)
                .accessibilityHidden(true)

                TextField("New Task", text: $composer.text, prompt: Text("Add a task, like “Call Sam tomorrow 3pm”"))
                    .textFieldStyle(.plain)
                    .font(.title2)
                    .focused($focused)
                    .onSubmit { submit(keepOpen: false) }
                    .onKeyPress(.return, phases: .down) { press in
                        guard press.modifiers.contains(.command) else { return .ignored }
                        submit(keepOpen: true)
                        return .handled
                    }
                    .disabled(composer.status == .sending)
                    .accessibilityIdentifier("quickaddbar.field")

                MenuBoardPill(composer: composer) { focused = true }
                    .controlSize(.regular)
            }
            .padding(.horizontal, 16)
            .frame(minHeight: Self.fieldHeight)

            if showsDetails {
                VStack(alignment: .leading, spacing: 6) {
                    if !parsed.tokens.isEmpty, composer.status == .idle {
                        MenuQuickAddChips(tokens: parsed.tokens)
                    }
                    MenuQuickAddStatusLine(status: composer.status) { key in
                        close()
                        MacAppDelegate.shared?.inFrontWindow { $0.openTask(key) }
                    }
                    if composer.status == .idle {
                        Text("Return to add to \(composer.boardName) · ⌘Return to add another")
                            .font(.subheadline)
                            .foregroundStyle(Palette.secondary)
                    }
                }
                .padding(.horizontal, 18)
                .padding(.bottom, 14)
                .transition(.opacity)
            }
        }
        // Chips arriving grow the glass downwards; the material thickens with it.
        .motion(Motion.snappy, value: showsDetails)
        .motion(Motion.standard, value: composer.status)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Quick Add")
        .accessibilityIdentifier("quickaddbar")
    }

    private func submit(keepOpen: Bool) {
        guard composer.canAdd else {
            if composer.isEmpty { close() }
            return
        }
        Task {
            let key = await composer.add()
            if case .failed = composer.status { return }
            added(key, keepOpen)
            if keepOpen { focused = true }
        }
    }
}
