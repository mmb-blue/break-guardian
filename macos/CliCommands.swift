import AppKit
import Foundation

enum CliCommands {
    /// Returns true if a CLI command was handled and the process should exit instead of launching the GUI.
    static func handleIfNeeded(_ args: [String]) -> Bool {
        guard args.count >= 2 else { return false }
        let cmd = args[1]
        switch cmd {
        case "--help", "-h", "help":
            printHelp()
            return true
        case "--logs", "logs":
            let count = args.count >= 3 ? (Int(args[2]) ?? 40) : 40
            printLogs(limit: count)
            return true
        case "--doctor", "doctor":
            printDoctor()
            return true
        case "--setup", "setup":
            runSetupWizard()
            return true
        default:
            return false
        }
    }

    private static func printHelp() {
        print("""
        Break Guardian — macOS notch focus & break companion

        Usage:
          BreakGuardian                 Launch the menu bar / notch companion UI
          BreakGuardian --setup         Interactive config wizard (language, music app, logs)
          BreakGuardian --logs [N]      Show the last N aligned event rows (default: 40)
          BreakGuardian --doctor        Inspect active config, timezone, music app & paths
          BreakGuardian --help          Show this help message
        """)
    }

    private static func printLogs(limit: Int) {
        let cfg = GuardianConfig.load()
        if let output = EventLogger.readTail(path: cfg.eventLogFile, lines: limit) {
            print(output)
        } else {
            print("No events logged yet at: \(GuardianConfig.expand(cfg.eventLogFile).path)")
        }
    }

    private static func printDoctor() {
        let cfg = GuardianConfig.load()
        let xdgPath = GuardianConfig.expand("~/.config/break-guardian/config.json").path
        let appSupportPath = GuardianConfig.expand("~/Library/Application Support/BreakGuardian/config.json").path
        let activeConfigPath = FileManager.default.fileExists(atPath: xdgPath)
            ? xdgPath
            : (FileManager.default.fileExists(atPath: appSupportPath) ? appSupportPath : "(built-in defaults)")

        let tz = TimeZone.autoupdatingCurrent
        let musicInstalled: String
        let bundleId = cfg.musicAppBundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        if bundleId.isEmpty {
            musicInstalled = "disabled"
        } else if let url = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            musicInstalled = "found (\(url.path))"
        } else {
            musicInstalled = "not found on this Mac (\(bundleId))"
        }

        let dailyPath = cfg.dailyDirURL?.path ?? "(disabled)"
        let dailyExists = cfg.dailyDirURL.map { FileManager.default.fileExists(atPath: $0.path) } ?? false
        let livePath = cfg.liveFileURL?.path ?? "(disabled)"
        let eventPath = GuardianConfig.expand(cfg.eventLogFile).path
        let uiPath = LocalWebViewGuard.uiDirectoryURL()?.path ?? "MISSING"

        print("""
        Break Guardian Doctor
        ---------------------
        Config file      : \(activeConfigPath)
        Language         : \(cfg.language)
        Timezone         : \(tz.identifier) (\(EventLogger.formatTimestamp(Date(), timeZone: tz)))
        UI assets        : \(uiPath)
        Music app        : \(cfg.musicAppName.isEmpty ? "(none)" : cfg.musicAppName) -> \(musicInstalled)
        Daily log format : \(cfg.dailyLogFormat)
        Daily log dir    : \(dailyPath)\(cfg.dailyDirURL != nil ? (dailyExists ? " [exists]" : " [missing]") : "")
        Live status file : \(livePath)
        Event log file   : \(eventPath)
        Event JSONL file : \(cfg.eventJsonlFile.isEmpty ? "(disabled)" : GuardianConfig.expand(cfg.eventJsonlFile).path)
        Water state file : \(cfg.waterFileURL.path)
        Pre-signal       : -\(cfg.preSignalMinutes) min | Idle freeze: \(cfg.idlePauseSeconds)s | Volume ratio: \(cfg.landingVolumeRatio)
        """)
    }

    private static func promptLine(_ question: String, defaultValue: String = "") -> String {
        let suffix = defaultValue.isEmpty ? "" : " [\(defaultValue)]"
        print("\(question)\(suffix): ", terminator: "")
        fflush(stdout)
        guard let line = readLine()?.trimmingCharacters(in: .whitespacesAndNewlines), !line.isEmpty else {
            return defaultValue
        }
        return line
    }

    private static func runSetupWizard() {
        print("""
        🐇 Break Guardian — Interactive Setup
        Writes human- & machine-readable config to ~/.config/break-guardian/config.json
        """)

        var cfg = GuardianConfig.load()

        print("""
        1) Interface language:
           [1] English
           [2] Français
        """)
        let defaultLangChoice = cfg.language == "fr" ? "2" : "1"
        let langChoice = promptLine("Choose language (1-2)", defaultValue: defaultLangChoice)
        switch langChoice {
        case "2":
            cfg.language = "fr"
        case "1":
            cfg.language = "en"
        default:
            cfg.language = GuardianConfig.normalizeLanguage(langChoice)
        }

        print("""

        2) Music player integration:
           [1] Apple Music (com.apple.Music)
           [2] Spotify (com.spotify.client)
           [3] ytm-rs (io.github.grapedjuice.ytm-rs)
           [4] Custom macOS bundle ID
           [5] None (disable music integration)
        """)
        let musicChoice = promptLine("Choose music preset (1-5)", defaultValue: "1")
        switch musicChoice {
        case "1":
            cfg.musicAppBundleId = "com.apple.Music"
            cfg.musicAppName = "Music"
        case "2":
            cfg.musicAppBundleId = "com.spotify.client"
            cfg.musicAppName = "Spotify"
        case "3":
            cfg.musicAppBundleId = "io.github.grapedjuice.ytm-rs"
            cfg.musicAppName = "ytm-rs"
        case "4":
            cfg.musicAppName = promptLine("Display name (e.g. Tidal)", defaultValue: cfg.musicAppName)
            let candidateBundle = promptLine("macOS bundle ID (e.g. com.tidal.desktop)", defaultValue: cfg.musicAppBundleId)
            if GuardianConfig.isValidBundleId(candidateBundle) {
                cfg.musicAppBundleId = candidateBundle
            } else {
                fputs("⚠️ Invalid bundle ID format (expected reverse-DNS like com.vendor.app); keeping previous value.\n", stderr)
            }
        case "5":
            cfg.musicAppBundleId = ""
            cfg.musicAppName = ""
        default:
            break
        }

        print("""

        3) Daily session log destination:
           [1] Obsidian Daily Notes (appends under ### 🐇 Sessions Focus in YYYY-MM-DD-Daily.md)
           [2] Plain Markdown folder (creates/appends YYYY-MM-DD.md)
           [3] Machine-readable JSONL (appends sessions.jsonl for Notion / scripts / shortcuts)
           [4] None (keep only ~/.break-guardian/events.log)
        """)
        let logChoice = promptLine("Choose daily log format (1-4)", defaultValue: "4")
        switch logChoice {
        case "1":
            cfg.dailyLogFormat = "obsidian"
            cfg.obsidianDailyDir = promptLine("Obsidian Daily folder path", defaultValue: "~/Documents/Obsidian/Daily")
            cfg.obsidianLiveFile = promptLine("Optional live status Markdown path (blank to skip)", defaultValue: "")
        case "2":
            cfg.dailyLogFormat = "markdown"
            cfg.obsidianDailyDir = promptLine("Markdown logs folder path", defaultValue: "~/Documents/BreakGuardian-Logs")
            cfg.obsidianLiveFile = ""
        case "3":
            cfg.dailyLogFormat = "jsonl"
            cfg.obsidianDailyDir = promptLine("JSONL folder path", defaultValue: "~/.break-guardian")
            cfg.obsidianLiveFile = ""
        default:
            cfg.dailyLogFormat = "none"
            cfg.obsidianDailyDir = ""
            cfg.obsidianLiveFile = ""
        }

        print("\n4) Event timeline log (column-aligned English audit trail):")
        cfg.eventLogFile = promptLine("Event log path", defaultValue: cfg.eventLogFile.isEmpty ? "~/.break-guardian/events.log" : cfg.eventLogFile)
        cfg.eventJsonlFile = promptLine("Optional JSONL event mirror path (blank to skip)", defaultValue: cfg.eventJsonlFile)

        let targetURL = GuardianConfig.expand("~/.config/break-guardian/config.json")
        do {
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
            let data = try encoder.encode(cfg)
            try GuardianConfig.writeAtomicSecure(data, to: targetURL, privateFile: true)
            print("\n✅ Saved config to \(targetURL.path) (permissions 0600)")
            print("Run `BreakGuardian --doctor` to verify paths or `BreakGuardian` to start.")
        } catch {
            fputs("❌ Failed to save config: \(error)\n", stderr)
            exit(1)
        }
    }
}
