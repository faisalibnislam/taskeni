import AppKit
import SwiftUI

/// Click, then press a shortcut with at least one of ⌘ ⌥ ⌃ (⇧ alone isn't enough). Esc cancels.
struct HotKeyRecorder: View {
    @Binding var keyCode: UInt32
    @Binding var modifiers: UInt32
    var onChange: () -> Void

    @State private var recording = false
    @State private var monitor: Any?

    var body: some View {
        Button {
            recording ? stop() : start()
        } label: {
            Text(recording ? "Type a shortcut…" : KeyCombo.display(keyCode: keyCode, modifiers: modifiers))
                .font(.body.monospaced())
                .frame(minWidth: 120)
        }
        .onDisappear(perform: stop)
    }

    private func start() {
        recording = true
        // Pause the current global shortcut so pressing it records instead of opening quick add.
        (NSApp.delegate as? AppDelegate)?.unregisterHotKey()
        monitor = NSEvent.addLocalMonitorForEvents(matching: .keyDown) { event in
            let flags = event.modifierFlags.intersection([.command, .option, .control, .shift])
            if event.keyCode == 53 && flags.isEmpty { // Esc
                stop()
                return nil
            }
            guard !flags.intersection([.command, .option, .control]).isEmpty else {
                NSSound.beep()
                return nil
            }
            keyCode = UInt32(event.keyCode)
            modifiers = KeyCombo.carbonModifiers(from: flags)
            stop()
            onChange()
            return nil
        }
    }

    private func stop() {
        if let monitor { NSEvent.removeMonitor(monitor) }
        monitor = nil
        if recording {
            recording = false
            _ = (NSApp.delegate as? AppDelegate)?.registerHotKey()
        }
    }
}
