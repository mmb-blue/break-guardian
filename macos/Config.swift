import Darwin
import Foundation

struct GuardianConfig: Codable {
    static let appVersion = "2.6.6"

    var language: String
    var obsidianDailyDir: String
    var obsidianLiveFile: String
    var waterStateFile: String
    var eventLogFile: String
    var eventJsonlFile: String
    var dailyLogFormat: String
    var musicAppBundleId: String
    var musicAppName: String
    var preSignalMinutes: Int
    var idlePauseSeconds: Int
    var stillThereCountdownSeconds: Int
    var landingVolumeRatio: Double
    var alarmVolume: Int
    var lunchPromptHour: Int
    var lunchPromptMinute: Int

    enum CodingKeys: String, CodingKey {
        case language = "language"
        case obsidianDailyDir = "obsidian_daily_dir"
        case obsidianLiveFile = "obsidian_live_file"
        case waterStateFile = "water_state_file"
        case eventLogFile = "event_log_file"
        case eventJsonlFile = "event_jsonl_file"
        case dailyLogFormat = "daily_log_format"
        case musicAppBundleId = "music_app_bundle_id"
        case musicAppName = "music_app_name"
        case preSignalMinutes = "pre_signal_minutes"
        case idlePauseSeconds = "idle_pause_seconds"
        case stillThereCountdownSeconds = "still_there_countdown_seconds"
        case landingVolumeRatio = "landing_volume_ratio"
        case alarmVolume = "alarm_volume"
        case lunchPromptHour = "lunch_prompt_hour"
        case lunchPromptMinute = "lunch_prompt_minute"
    }

    static let `default` = GuardianConfig(
        language: "en",
        obsidianDailyDir: "",
        obsidianLiveFile: "",
        waterStateFile: "~/.break-guardian/water_state.json",
        eventLogFile: "~/.break-guardian/events.log",
        eventJsonlFile: "",
        dailyLogFormat: "none",
        musicAppBundleId: "",
        musicAppName: "",
        preSignalMinutes: 5,
        idlePauseSeconds: 300,
        stillThereCountdownSeconds: 60,
        landingVolumeRatio: 0.55,
        alarmVolume: 80,
        lunchPromptHour: 13,
        lunchPromptMinute: 0
    )

    init(
        language: String = "en",
        obsidianDailyDir: String,
        obsidianLiveFile: String,
        waterStateFile: String,
        eventLogFile: String = "~/.break-guardian/events.log",
        eventJsonlFile: String = "",
        dailyLogFormat: String = "obsidian",
        musicAppBundleId: String,
        musicAppName: String,
        preSignalMinutes: Int,
        idlePauseSeconds: Int,
        stillThereCountdownSeconds: Int = 60,
        landingVolumeRatio: Double,
        alarmVolume: Int = 80,
        lunchPromptHour: Int,
        lunchPromptMinute: Int
    ) {
        self.language = Self.normalizeLanguage(language)
        self.obsidianDailyDir = obsidianDailyDir
        self.obsidianLiveFile = obsidianLiveFile
        self.waterStateFile = waterStateFile
        self.eventLogFile = eventLogFile
        self.eventJsonlFile = eventJsonlFile
        self.dailyLogFormat = dailyLogFormat
        self.musicAppBundleId = musicAppBundleId
        self.musicAppName = musicAppName
        self.preSignalMinutes = preSignalMinutes
        self.idlePauseSeconds = idlePauseSeconds
        self.stillThereCountdownSeconds = stillThereCountdownSeconds
        self.landingVolumeRatio = landingVolumeRatio
        self.alarmVolume = max(15, min(100, alarmVolume))
        self.lunchPromptHour = lunchPromptHour
        self.lunchPromptMinute = lunchPromptMinute
    }

    // Tolerate partial config.json files by falling back per field to .default
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let d = GuardianConfig.default
        self.language = Self.normalizeLanguage(try c.decodeIfPresent(String.self, forKey: .language) ?? d.language)
        self.obsidianDailyDir = try c.decodeIfPresent(String.self, forKey: .obsidianDailyDir) ?? d.obsidianDailyDir
        self.obsidianLiveFile = try c.decodeIfPresent(String.self, forKey: .obsidianLiveFile) ?? d.obsidianLiveFile
        self.waterStateFile = try c.decodeIfPresent(String.self, forKey: .waterStateFile) ?? d.waterStateFile
        self.eventLogFile = try c.decodeIfPresent(String.self, forKey: .eventLogFile) ?? d.eventLogFile
        self.eventJsonlFile = try c.decodeIfPresent(String.self, forKey: .eventJsonlFile) ?? d.eventJsonlFile
        let inferredFormat = self.obsidianDailyDir.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "none" : "obsidian"
        self.dailyLogFormat = try c.decodeIfPresent(String.self, forKey: .dailyLogFormat) ?? inferredFormat
        self.musicAppBundleId = try c.decodeIfPresent(String.self, forKey: .musicAppBundleId) ?? d.musicAppBundleId
        self.musicAppName = try c.decodeIfPresent(String.self, forKey: .musicAppName) ?? d.musicAppName
        self.preSignalMinutes = max(1, min(30, try c.decodeIfPresent(Int.self, forKey: .preSignalMinutes) ?? d.preSignalMinutes))
        self.idlePauseSeconds = max(30, try c.decodeIfPresent(Int.self, forKey: .idlePauseSeconds) ?? d.idlePauseSeconds)
        self.stillThereCountdownSeconds = max(15, min(300, try c.decodeIfPresent(Int.self, forKey: .stillThereCountdownSeconds) ?? d.stillThereCountdownSeconds))
        let rawRatio = try c.decodeIfPresent(Double.self, forKey: .landingVolumeRatio) ?? d.landingVolumeRatio
        self.landingVolumeRatio = max(0.1, min(1.0, rawRatio))
        let rawAlarm = try c.decodeIfPresent(Int.self, forKey: .alarmVolume) ?? d.alarmVolume
        self.alarmVolume = max(15, min(100, rawAlarm))
        self.lunchPromptHour = max(0, min(23, try c.decodeIfPresent(Int.self, forKey: .lunchPromptHour) ?? d.lunchPromptHour))
        self.lunchPromptMinute = max(0, min(59, try c.decodeIfPresent(Int.self, forKey: .lunchPromptMinute) ?? d.lunchPromptMinute))
    }

    static func configFileCandidates() -> [URL] {
        let configURL = expand("~/Library/Application Support/BreakGuardian/config.json")
        let xdgURL = expand("~/.config/break-guardian/config.json")
        return [xdgURL, configURL]
    }

    static func hasSavedConfig() -> Bool {
        configFileCandidates().contains { FileManager.default.fileExists(atPath: $0.path) }
    }

    static func configSaveURL() -> URL {
        let candidates = configFileCandidates()
        for url in candidates where FileManager.default.fileExists(atPath: url.path) {
            return url
        }
        return candidates[0]
    }

    @discardableResult
    static func save(_ config: GuardianConfig, to customURL: URL? = nil) throws -> URL {
        let targetURL = customURL ?? configSaveURL()
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        let data = try encoder.encode(config)
        try writeAtomicSecure(data, to: targetURL, privateFile: true)
        return targetURL
    }

    static func load() -> GuardianConfig {
        for url in configFileCandidates() {
            guard FileManager.default.fileExists(atPath: url.path) else { continue }
            do {
                let data = try Data(contentsOf: url)
                return try JSONDecoder().decode(GuardianConfig.self, from: data)
            } catch {
                fputs("⚠️ BreakGuardian: failed to parse config at \(url.path): \(error)\n", stderr)
            }
        }
        return .default
    }

    static func normalizeDailyLogFormat(_ raw: String) -> String {
        switch raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
        case "markdown", "obsidian", "jsonl", "none":
            return raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        default:
            return "none"
        }
    }

    func updatingUserSettings(
        language rawLang: String,
        musicBundleId rawBundleId: String,
        musicName rawMusicName: String,
        dailyLogFormat rawFormat: String,
        obsidianDailyDir rawDailyDir: String
    ) -> GuardianConfig {
        var next = self
        next.language = Self.normalizeLanguage(rawLang)

        let cleanBundle = rawBundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleanBundle.isEmpty {
            next.musicAppBundleId = ""
            next.musicAppName = ""
        } else if Self.isValidBundleId(cleanBundle) {
            next.musicAppBundleId = cleanBundle
            let cleanName = String(Self.stripControlScalars(rawMusicName).trimmingCharacters(in: .whitespacesAndNewlines).prefix(48))
            next.musicAppName = cleanName.isEmpty ? cleanBundle : cleanName
        }

        let fmt = Self.normalizeDailyLogFormat(rawFormat)
        let cleanDir = Self.stripControlScalars(rawDailyDir).trimmingCharacters(in: .whitespacesAndNewlines)
        if fmt != "none", !cleanDir.isEmpty {
            let expanded = Self.expand(cleanDir)
            if Self.isSafeDestination(expanded) {
                next.dailyLogFormat = fmt
                next.obsidianDailyDir = cleanDir
            } else {
                next.dailyLogFormat = "none"
                next.obsidianDailyDir = ""
            }
        } else {
            next.dailyLogFormat = "none"
            next.obsidianDailyDir = ""
        }

        return next
    }

    static func normalizeLanguage(_ raw: String) -> String {
        let lower = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return lower.hasPrefix("fr") ? "fr" : "en"
    }

    static func expand(_ path: String) -> URL {
        let expanded: String
        if let envHome = ProcessInfo.processInfo.environment["HOME"], !envHome.isEmpty,
           (path == "~" || path.hasPrefix("~/")) {
            expanded = path == "~" ? envHome : envHome + String(path.dropFirst())
        } else {
            expanded = (path as NSString).expandingTildeInPath
        }
        return URL(fileURLWithPath: expanded).standardizedFileURL.resolvingSymlinksInPath()
    }

    var dailyDirURL: URL? {
        let trimmed = obsidianDailyDir.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let url = Self.expand(trimmed)
        return Self.isSafeDestination(url) ? url : nil
    }
    var liveFileURL: URL? {
        let trimmed = obsidianLiveFile.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let url = Self.expand(trimmed)
        return Self.isSafeDestination(url, allowedExtensions: ["md", "markdown", "txt"]) ? url : nil
    }
    var waterFileURL: URL { Self.expand(waterStateFile) }

    // MARK: - Security & Sanitizing Helpers

    static func stripControlScalars(_ text: String, collapseNewlines: Bool = true) -> String {
        var out = String.UnicodeScalarView()
        for scalar in text.unicodeScalars {
            let v = scalar.value
            if v == 0x0A || v == 0x0D || v == 0x09 {
                if collapseNewlines {
                    out.append(UnicodeScalar(0x20))
                }
                continue
            }
            // Strip ASCII controls (including ESC 0x1B), DEL (0x7F), C1 (0x80..0x9F), and bidi overrides.
            if v < 0x20 || v == 0x7F || (v >= 0x80 && v <= 0x9F)
                || v == 0x200E || v == 0x200F
                || (v >= 0x202A && v <= 0x202E)
                || (v >= 0x2066 && v <= 0x2069) {
                continue
            }
            out.append(scalar)
        }
        return String(out)
    }

    static func isValidBundleId(_ raw: String) -> Bool {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= 128,
              trimmed.contains("."), !trimmed.contains(".."),
              !trimmed.hasPrefix("."), !trimmed.hasSuffix(".") else {
            return false
        }
        return trimmed.unicodeScalars.allSatisfy { s in
            (s.value >= 0x30 && s.value <= 0x39) // 0-9
            || (s.value >= 0x41 && s.value <= 0x5A) // A-Z
            || (s.value >= 0x61 && s.value <= 0x7A) // a-z
            || s.value == 0x2D // -
            || s.value == 0x2E // .
        }
    }

    static func isSymlink(at url: URL) -> Bool {
        var st = stat()
        guard lstat(url.path, &st) == 0 else { return false }
        return (st.st_mode & S_IFMT) == S_IFLNK
    }

    static func isSafeDestination(_ url: URL, allowedExtensions: [String] = []) -> Bool {
        let resolved = url.standardizedFileURL.resolvingSymlinksInPath()
        let path = resolved.path
        let forbiddenPrefixes = ["/System", "/usr/", "/bin/", "/sbin/", "/etc", "/private/etc", "/private/var/root"]
        if forbiddenPrefixes.contains(where: { path == $0 || path.hasPrefix($0) }) {
            return false
        }
        if path.hasPrefix("/Library/") && !path.hasPrefix("/Library/Mobile Documents/") {
            return false
        }
        let home = expand("~").path
        let sensitiveHome = [
            "/.ssh", "/.gnupg", "/.aws",
            "/.zshrc", "/.zprofile", "/.zshenv", "/.bashrc", "/.bash_profile", "/.profile",
            "/Library/LaunchAgents", "/Library/LaunchDaemons"
        ]
        if sensitiveHome.contains(where: { path == home + $0 || path.hasPrefix(home + $0 + "/") }) {
            return false
        }
        if !allowedExtensions.isEmpty {
            let ext = resolved.pathExtension.lowercased()
            if !allowedExtensions.contains(ext) { return false }
        }
        return true
    }

    static func ensureDirectory(at dir: URL, privatePermissions: Bool) throws {
        let fm = FileManager.default
        if privatePermissions {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
            try? fm.setAttributes([.posixPermissions: 0o700], ofItemAtPath: dir.path)
        } else {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        }
    }

    static func rotatedBackupURL(for url: URL) -> URL {
        let ext = url.pathExtension
        let base = url.deletingPathExtension()
        if ext.isEmpty {
            return url.appendingPathExtension("prev")
        }
        return base.appendingPathExtension("prev").appendingPathExtension(ext)
    }

    static func rotateIfOversized(url: URL, maxBytes: UInt64) {
        let fm = FileManager.default
        guard !isSymlink(at: url),
              let attrs = try? fm.attributesOfItem(atPath: url.path),
              let size = attrs[.size] as? UInt64,
              size >= maxBytes else { return }
        let backupURL = rotatedBackupURL(for: url)
        guard !isSymlink(at: backupURL) else { return }
        try? fm.removeItem(at: backupURL)
        try? fm.moveItem(at: url, to: backupURL)
    }

    static func writeAtomicSecure(_ data: Data, to url: URL, privateFile: Bool) throws {
        if isSymlink(at: url) {
            throw NSError(domain: "BreakGuardian", code: 1, userInfo: [NSLocalizedDescriptionKey: "Refusing to write through symlink at \(url.path)"])
        }
        try ensureDirectory(at: url.deletingLastPathComponent(), privatePermissions: privateFile)
        try data.write(to: url, options: .atomic)
        if privateFile {
            try? FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
        }
    }

    static func appendLineSecure(
        _ line: String,
        to url: URL,
        headerIfNew: String? = nil,
        maxBytes: UInt64 = 2_000_000,
        privateFile: Bool = true
    ) {
        guard isSafeDestination(url), !isSymlink(at: url) else { return }
        try? ensureDirectory(at: url.deletingLastPathComponent(), privatePermissions: privateFile)
        rotateIfOversized(url: url, maxBytes: maxBytes)

        let mode: mode_t = privateFile ? 0o600 : 0o644
        let fd = Darwin.open(url.path, O_WRONLY | O_APPEND | O_CREAT | O_NOFOLLOW, mode)
        guard fd >= 0 else { return }
        defer { Darwin.close(fd) }

        var st = stat()
        var payload = ""
        if fstat(fd, &st) == 0, st.st_size == 0, let header = headerIfNew {
            payload += header + "\n"
        }
        payload += line + "\n"

        guard let data = payload.data(using: .utf8) else { return }
        let handle = FileHandle(fileDescriptor: fd, closeOnDealloc: false)
        do {
            try handle.write(contentsOf: data)
        } catch {
            fputs("⚠️ BreakGuardian: log append failed at \(url.path): \(error)\n", stderr)
        }
    }
}
