import AppKit

// AppKit entry point. NSApplication holds its delegate weakly, so keep a strong reference here.
let appDelegate = AppDelegate()
NSApplication.shared.delegate = appDelegate
_ = NSApplicationMain(CommandLine.argc, CommandLine.unsafeArgv)
