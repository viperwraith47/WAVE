import Foundation
import AppKit

// Create and configure the application
let app = NSApplication.shared
app.setActivationPolicy(.accessory)

// Create app delegate
let delegate = AppDelegate()
app.delegate = delegate

// Run the application
_ = NSApplicationMain(CommandLine.argc, CommandLine.unsafeArgv)