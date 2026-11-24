// mac-window-shot <pid> <out.png>: captures the largest on-screen window of the process.
// TASKENI_SHOT_PICK=front takes the frontmost one instead (a Settings window over the main one);
// TASKENI_SHOT_LAYER=any includes windows above the normal layer (the menu bar panel, the quick-add bar).
import CoreGraphics
import Foundation

let args = CommandLine.arguments
guard args.count == 3, let pid = Int(args[1]) else { print("usage: mac-window-shot <pid> <out.png>"); exit(2) }
let out = args[2]
let list = CGWindowListCopyWindowInfo([.optionOnScreenOnly, .excludeDesktopElements], kCGNullWindowID) as? [[String: Any]] ?? []
func area(_ w: [String: Any]) -> CGFloat {
    let r = w[kCGWindowBounds as String] as? [String: CGFloat] ?? [:]
    return (r["Width"] ?? 0) * (r["Height"] ?? 0)
}
let env = ProcessInfo.processInfo.environment
let anyLayer = env["TASKENI_SHOT_LAYER"] == "any"
let wins = list.filter {
    ($0[kCGWindowOwnerPID as String] as? Int) == pid && (anyLayer || ($0[kCGWindowLayer as String] as? Int) == 0) && area($0) > 40_000
}
// The list is front to back.
guard let best = env["TASKENI_SHOT_PICK"] == "front" ? wins.first : wins.max(by: { area($0) < area($1) }), let id = best[kCGWindowNumber as String] as? Int else {
    print("no window"); exit(1)
}
let p = Process()
p.executableURL = URL(fileURLWithPath: "/usr/sbin/screencapture")
p.arguments = ["-x", "-o", "-l", String(id), out]
try p.run()
p.waitUntilExit()
print(out)
