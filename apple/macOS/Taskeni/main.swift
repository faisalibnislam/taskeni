import AppKit

// Crash reporting first, so a crash during launch is caught (only when the build has a DSN).
CrashReporter.start()
// AppKit entry point. NSApplication holds its delegate weakly, so keep a strong reference here.
let appDelegate = AppDelegate()
NSApplication.shared.delegate = appDelegate
CrashReporter.setWorkspace(appDelegate.model.linkInfo?.workspaceId)
_ = NSApplicationMain(CommandLine.argc, CommandLine.unsafeArgv)
