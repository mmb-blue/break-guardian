import AppKit

final class AppDelegate: NSObject, NSApplicationDelegate {
    private var controller: IslandWindowController?

    func applicationDidFinishLaunching(_ notification: Notification) {
        if let bundleId = Bundle.main.bundleIdentifier {
            let myPid = ProcessInfo.processInfo.processIdentifier
            let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleId)
                .filter { $0.processIdentifier != myPid }
            if !others.isEmpty {
                NSApp.terminate(nil)
                return
            }
        }
        NSApplication.shared.setActivationPolicy(.accessory)
        installEditMenu()

        let config = GuardianConfig.load()
        let needsSetup = !GuardianConfig.hasSavedConfig()
        let logger = EventLogger(logPath: config.eventLogFile, jsonlPath: config.eventJsonlFile)
        let bridge = SystemBridge(config: config, logger: logger)
        let island = IslandWindowController(config: config, bridge: bridge, logger: logger, needsSetup: needsSetup)
        self.controller = island

        let tz = TimeZone.autoupdatingCurrent.identifier
        let musicDesc = config.musicAppName.isEmpty ? "none" : config.musicAppName
        logger.log(source: .system, event: "APP_START", mode: "sleep", details: "lang=\(config.language) | tz=\(tz) | music=\(musicDesc) | daily_log=\(config.dailyLogFormat)")
        island.show(expandOnFirstOpen: needsSetup)
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        controller?.openCardFromHost()
        return true
    }

    private func installEditMenu() {
        let mainMenu = NSMenu()
        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)

        let editItem = NSMenuItem()
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        let redoItem = editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        redoItem.keyEquivalentModifierMask = [.command, .shift]
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu
        mainMenu.addItem(editItem)

        NSApp.mainMenu = mainMenu
    }
}

@main
enum BreakGuardianMain {
    private static var retainedDelegate: AppDelegate?

    static func main() {
        if CliCommands.handleIfNeeded(CommandLine.arguments) {
            return
        }
        let app = NSApplication.shared
        let delegate = AppDelegate()
        retainedDelegate = delegate // Keep strong ref because NSApplication.delegate is weak under -O
        app.delegate = delegate
        app.run()
    }
}
