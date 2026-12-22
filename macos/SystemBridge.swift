import Foundation
import AppKit
import CoreAudio
import CoreGraphics

final class SystemBridge {
    private(set) var config: GuardianConfig
    private let logger: EventLogger
    private let volumeLock = NSLock()
    private var savedVolumeBeforeDuck: Int?
    private var fadeGeneration: UInt64 = 0
    private var pendingFadeItems: [DispatchWorkItem] = []
    private let waterQueue = DispatchQueue(label: "breakGuardian.waterState")
    private var musicPrefEnabled: Bool

    // MediaRemote dynamic symbols
    private let mediaRemoteHandle: UnsafeMutableRawPointer?
    private typealias MRIsPlayingFn = @convention(c) (DispatchQueue, @escaping (Bool) -> Void) -> Void
    private typealias MRSendCmdFn = @convention(c) (UInt32, CFDictionary?) -> Bool

    // Lunch state for the day
    private var lunchDate: String = ""
    private var lunchDoneToday: Bool = false
    private var lunchSnoozedUntil: Date = .distantPast
    private var hadLunchBreakToday: Bool = false

    private var activeChimeSounds: [NSSound] = []
    private var chimeGeneration: UInt64 = 0

    private static let musicPrefKey = "breakGuardian.musicEnabled"
    private static let legacyMusicPrefKey = "bg_music_enabled"

    init(config: GuardianConfig, logger: EventLogger? = nil) {
        self.config = config
        self.logger = logger ?? EventLogger(logPath: config.eventLogFile, jsonlPath: config.eventJsonlFile)
        if let stored = UserDefaults.standard.object(forKey: Self.musicPrefKey) as? Bool {
            self.musicPrefEnabled = stored
        } else if let legacy = UserDefaults.standard.object(forKey: Self.legacyMusicPrefKey) as? Bool {
            self.musicPrefEnabled = legacy
            UserDefaults.standard.set(legacy, forKey: Self.musicPrefKey)
        } else {
            self.musicPrefEnabled = true
        }
        self.mediaRemoteHandle = dlopen("/System/Library/PrivateFrameworks/MediaRemote.framework/MediaRemote", RTLD_NOW)
    }

    var isMusicPrefEnabled: Bool {
        get { musicPrefEnabled }
        set {
            musicPrefEnabled = newValue
            UserDefaults.standard.set(newValue, forKey: Self.musicPrefKey)
        }
    }

    func updateConfig(_ nextConfig: GuardianConfig) {
        self.config = nextConfig
    }

    static func detectInstalledMusicApps(including current: (bundleId: String, name: String)? = nil) -> [[String: String]] {
        let candidates: [(bundleId: String, name: String)] = [
            ("com.spotify.client", "Spotify"),
            ("com.apple.Music", "Apple Music"),
            ("io.github.grapedjuice.ytm-rs", "ytm-rs"),
            ("com.github.th-ch.youtube-music", "YouTube Music"),
            ("com.tidal.desktop", "Tidal"),
            ("com.deezer.deezer-desktop", "Deezer"),
            ("org.videolan.vlc", "VLC")
        ]
        var result: [[String: String]] = []
        var seen = Set<String>()
        for item in candidates {
            if NSWorkspace.shared.urlForApplication(withBundleIdentifier: item.bundleId) != nil {
                result.append(["bundleId": item.bundleId, "name": item.name])
                seen.insert(item.bundleId)
            }
        }
        if let cur = current {
            let cleanId = cur.bundleId.trimmingCharacters(in: .whitespacesAndNewlines)
            if GuardianConfig.isValidBundleId(cleanId), !seen.contains(cleanId) {
                let cleanName = cur.name.trimmingCharacters(in: .whitespacesAndNewlines)
                result.append(["bundleId": cleanId, "name": cleanName.isEmpty ? cleanId : cleanName])
            }
        }
        return result
    }

    // MARK: - CoreAudio Microphone Detection
    func isMicrophoneInUse() -> Bool {
        var devSize: UInt32 = 0
        var addr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let statusSize = AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &devSize)
        guard statusSize == noErr, devSize > 0 else { return false }

        let count = Int(devSize) / MemoryLayout<AudioDeviceID>.size
        var deviceIDs = [AudioDeviceID](repeating: 0, count: count)
        let statusData = AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &addr, 0, nil, &devSize, &deviceIDs)
        guard statusData == noErr else { return false }

        for devID in deviceIDs {
            var streamAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyStreams,
                mScope: kAudioObjectPropertyScopeInput,
                mElement: kAudioObjectPropertyElementMain
            )
            var streamSize: UInt32 = 0
            if AudioObjectGetPropertyDataSize(devID, &streamAddr, 0, nil, &streamSize) == noErr, streamSize > 0 {
                var runAddr = AudioObjectPropertyAddress(
                    mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
                    mScope: kAudioObjectPropertyScopeGlobal,
                    mElement: kAudioObjectPropertyElementMain
                )
                var isRunning: UInt32 = 0
                var runSize = UInt32(MemoryLayout<UInt32>.size)
                if AudioObjectGetPropertyData(devID, &runAddr, 0, nil, &runSize, &isRunning) == noErr, isRunning != 0 {
                    return true
                }
            }
        }
        return false
    }

    // MARK: - Idle Detection (seconds)
    func idleSeconds() -> TimeInterval {
        let events: [CGEventType] = [
            .mouseMoved,
            .keyDown,
            .leftMouseDown,
            .rightMouseDown,
            .scrollWheel,
            .flagsChanged
        ]
        return events.map {
            CGEventSource.secondsSinceLastEventType(.combinedSessionState, eventType: $0)
        }.min() ?? 0
    }

    // MARK: - Music Control (ytm-rs + CoreAudio Output + MediaRemote + Volume Fade/Restore)
    @available(macOS 14.2, *)
    private func isMusicAppOutputRunningCoreAudio() -> Bool? {
        var listAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &listAddr, 0, nil, &size) == noErr,
              size > 0 else { return nil }

        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        var procs = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &listAddr, 0, nil, &size, &procs) == noErr else {
            return nil
        }

        var musicBundles: Set<String> = [
            "com.spotify.client",
            "com.apple.Music"
        ]
        let configuredBundle = config.musicAppBundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        if !configuredBundle.isEmpty {
            musicBundles.insert(configuredBundle)
        }

        for procID in procs {
            var outAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyIsRunningOutput,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var isOut: UInt32 = 0
            var outSize = UInt32(MemoryLayout<UInt32>.size)
            guard AudioObjectGetPropertyData(procID, &outAddr, 0, nil, &outSize, &isOut) == noErr,
                  isOut != 0 else { continue }

            var bidAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyBundleID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var bidRef: Unmanaged<CFString>?
            var bidSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            if AudioObjectGetPropertyData(procID, &bidAddr, 0, nil, &bidSize, &bidRef) == noErr,
               let bundleID = bidRef?.takeRetainedValue() as String?,
               musicBundles.contains(bundleID) {
                return true
            }
        }
        return false
    }

    func checkIsMediaPlaying(completion: @escaping (Bool) -> Void) {
        if #available(macOS 14.2, *), let caPlaying = isMusicAppOutputRunningCoreAudio() {
            DispatchQueue.main.async {
                completion(caPlaying)
            }
            return
        }
        guard let handle = mediaRemoteHandle,
              let sym = dlsym(handle, "MRMediaRemoteGetNowPlayingApplicationIsPlaying") else {
            DispatchQueue.main.async {
                completion(false)
            }
            return
        }
        let fn = unsafeBitCast(sym, to: MRIsPlayingFn.self)
        fn(DispatchQueue.global(qos: .userInitiated)) { playing in
            DispatchQueue.main.async {
                completion(playing)
            }
        }
    }

    private func sendMediaCommand(_ command: UInt32) {
        guard let handle = mediaRemoteHandle,
              let sym = dlsym(handle, "MRMediaRemoteSendCommand") else { return }
        let fn = unsafeBitCast(sym, to: MRSendCmdFn.self)
        _ = fn(command, nil)
    }

    func openMusicApp(activate: Bool = true) {
        let bundleId = config.musicAppBundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard GuardianConfig.isValidBundleId(bundleId) else { return }
        if let appURL = NSWorkspace.shared.urlForApplication(withBundleIdentifier: bundleId) {
            let cfg = NSWorkspace.OpenConfiguration()
            cfg.activates = activate
            NSWorkspace.shared.openApplication(at: appURL, configuration: cfg, completionHandler: nil)
        }
    }

    private func cancelPendingFadesLocked() -> UInt64 {
        fadeGeneration &+= 1
        pendingFadeItems.forEach { $0.cancel() }
        pendingFadeItems.removeAll()
        return fadeGeneration
    }

    func startMusicIfEnabled(_ enabled: Bool) {
        volumeLock.lock()
        savedVolumeBeforeDuck = nil
        _ = cancelPendingFadesLocked()
        volumeLock.unlock()

        guard enabled else { return }
        let bundleId = config.musicAppBundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !bundleId.isEmpty else { return }

        let isRunning = NSWorkspace.shared.runningApplications.contains {
            $0.bundleIdentifier == bundleId
        }
        if !isRunning {
            openMusicApp(activate: false)
            DispatchQueue.global().asyncAfter(deadline: .now() + 1.8) { [weak self] in
                self?.sendMediaCommand(0) // kMRPlay
            }
            return
        }

        checkIsMediaPlaying { [weak self] playing in
            if !playing {
                self?.sendMediaCommand(0) // kMRPlay
            }
        }
    }

    func toggleMusicPlayPause(wantPlaying: Bool) {
        let bundleId = config.musicAppBundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !bundleId.isEmpty else { return }
        if wantPlaying {
            let isRunning = NSWorkspace.shared.runningApplications.contains {
                $0.bundleIdentifier == bundleId
            }
            if !isRunning {
                openMusicApp(activate: false)
                DispatchQueue.global().asyncAfter(deadline: .now() + 1.8) { [weak self] in
                    self?.sendMediaCommand(0)
                }
            } else {
                sendMediaCommand(0) // kMRPlay
            }
        } else {
            sendMediaCommand(1) // kMRPause
        }
    }

    func duckVolumeForLanding() {
        volumeLock.lock()
        let alreadyDucked = savedVolumeBeforeDuck != nil
        volumeLock.unlock()
        guard !alreadyDucked else { return }

        checkIsMediaPlaying { [weak self] playing in
            guard let self = self, playing else { return }
            DispatchQueue.global(qos: .utility).async { [weak self] in
                guard let self = self, let current = self.readOutputVolume(), current > 4 else { return }

                self.volumeLock.lock()
                if self.savedVolumeBeforeDuck != nil {
                    self.volumeLock.unlock()
                    return
                }
                self.savedVolumeBeforeDuck = current
                let gen = self.cancelPendingFadesLocked()

                let ratio = max(0.1, min(1.0, self.config.landingVolumeRatio))
                let target = max(4, Int(Double(current) * ratio))
                let step1 = max(target, Int(Double(current) * (1.0 - (1.0 - ratio) * 0.33)))
                let step2 = max(target, Int(Double(current) * (1.0 - (1.0 - ratio) * 0.66)))
                let steps: [(TimeInterval, Int)] = [(0.0, step1), (0.35, step2), (0.70, target)]

                var items: [DispatchWorkItem] = []
                for (_, vol) in steps {
                    let item = DispatchWorkItem { [weak self] in
                        guard let self = self else { return }
                        self.volumeLock.lock()
                        let valid = (self.fadeGeneration == gen && self.savedVolumeBeforeDuck != nil)
                        self.volumeLock.unlock()
                        if valid {
                            self.setOutputVolume(vol)
                        }
                    }
                    items.append(item)
                    self.pendingFadeItems.append(item)
                }
                self.volumeLock.unlock()

                for (idx, (delay, _)) in steps.enumerated() {
                    if delay == 0 {
                        DispatchQueue.global(qos: .utility).async(execute: items[idx])
                    } else {
                        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay, execute: items[idx])
                    }
                }
            }
        }
    }

    func restoreVolumeOnly() {
        volumeLock.lock()
        let saved = savedVolumeBeforeDuck
        savedVolumeBeforeDuck = nil
        _ = cancelPendingFadesLocked()
        volumeLock.unlock()

        guard let vol = saved else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            self?.setOutputVolume(vol)
        }
    }

    func stopMusicAndRestoreVolumeForBreak(musicWasEnabled: Bool) {
        checkIsMediaPlaying { [weak self] playing in
            if playing || musicWasEnabled {
                self?.sendMediaCommand(1) // kMRPause
            }
        }
        volumeLock.lock()
        let saved = savedVolumeBeforeDuck
        savedVolumeBeforeDuck = nil
        _ = cancelPendingFadesLocked()
        volumeLock.unlock()

        if let vol = saved {
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.5) { [weak self] in
                self?.setOutputVolume(vol)
            }
        }
    }

    private func resolveSystemSound(_ candidates: [String]) -> NSSound? {
        for name in candidates {
            if let sound = NSSound(named: NSSound.Name(name)) {
                return sound
            }
        }
        return nil
    }

    func playGentlePauseChime() {
        pauseMusicForChimeAndRing(doubleSalve: true, onPausedResult: nil)
    }

    func playStillThereChime(onMusicPaused: ((Bool) -> Void)? = nil) {
        pauseMusicForChimeAndRing(doubleSalve: true, onPausedResult: onMusicPaused)
    }

    func resumeMusicAfterChimeIfNeeded(_ shouldResume: Bool) {
        guard shouldResume else { return }
        DispatchQueue.main.async { [weak self] in
            self?.sendMediaCommand(0) // kMRPlay
        }
    }

    private func pauseMusicForChimeAndRing(doubleSalve: Bool, onPausedResult: ((Bool) -> Void)?) {
        guard !isMicrophoneInUse() else {
            DispatchQueue.main.async { onPausedResult?(false) }
            return
        }
        checkIsMediaPlaying { [weak self] playing in
            guard let self = self else { return }
            if playing {
                self.sendMediaCommand(1) // kMRPause so chime rings cleanly in silence
                onPausedResult?(true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { [weak self] in
                    self?.playGentleChime(doubleSalve: doubleSalve)
                }
            } else {
                onPausedResult?(false)
                self.playGentleChime(doubleSalve: doubleSalve)
            }
        }
    }

    private func playGentleChime(doubleSalve: Bool) {
        guard !isMicrophoneInUse() else { return }
        DispatchQueue.main.async { [weak self] in
            guard let self = self else { return }
            self.chimeGeneration &+= 1
            let gen = self.chimeGeneration
            self.activeChimeSounds.forEach { $0.stop() }
            self.activeChimeSounds.removeAll()

            var schedule: [(TimeInterval, [String])] = [
                (0.0, ["Glass", "Ping", "Tink"]),
                (0.38, ["Hero", "Glass", "Ping"])
            ]
            if doubleSalve {
                schedule.append((1.25, ["Glass", "Ping", "Tink"]))
                schedule.append((1.63, ["Hero", "Glass", "Ping"]))
            }

            for (delay, candidates) in schedule {
                let playNote = { [weak self] in
                    guard let self = self,
                          self.chimeGeneration == gen,
                          !self.isMicrophoneInUse(),
                          let sound = self.resolveSystemSound(candidates) else { return }
                    sound.volume = 1.0
                    sound.play()
                    self.activeChimeSounds.append(sound)
                }
                if delay == 0 {
                    playNote()
                } else {
                    DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: playNote)
                }
            }
        }
    }

    private func runOsascript(_ script: String, timeoutSeconds: TimeInterval = 2.5) -> String? {
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/osascript")
        proc.arguments = ["-e", script]
        let pipe = Pipe()
        proc.standardOutput = pipe
        proc.standardError = Pipe()
        let done = DispatchSemaphore(value: 0)
        proc.terminationHandler = { _ in done.signal() }
        do {
            try proc.run()
            if done.wait(timeout: .now() + timeoutSeconds) == .timedOut {
                if proc.isRunning { proc.terminate() }
                return nil
            }
            let data = pipe.fileHandleForReading.readDataToEndOfFile()
            return String(data: data, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines)
        } catch {
            return nil
        }
    }

    private func readOutputVolume() -> Int? {
        guard let out = runOsascript("output volume of (get volume settings)"),
              let val = Int(out) else { return nil }
        return val
    }

    private func setOutputVolume(_ value: Int) {
        let clamped = max(0, min(100, value))
        _ = runOsascript("set volume output volume \(clamped)")
    }

    // MARK: - Water State Sync (Single source of truth)
    func currentWaterCount() -> Int {
        waterQueue.sync {
            let today = Self.todayString()
            let url = config.waterFileURL
            guard let data = try? Data(contentsOf: url),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return 0
            }
            if (json["date"] as? String) != today {
                return 0
            }
            return json["drinks_count"] as? Int ?? 0
        }
    }

    func incrementWaterCount() -> Int {
        waterQueue.sync {
            let today = Self.todayString()
            let url = config.waterFileURL
            var json: [String: Any] = [:]
            if let data = try? Data(contentsOf: url),
               let existing = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                json = existing
            }

            let currentCount: Int
            if (json["date"] as? String) == today {
                currentCount = (json["drinks_count"] as? Int ?? 0) + 1
            } else {
                currentCount = 1
                json["date"] = today
                json["active_seconds"] = 0
            }

            json["drinks_count"] = currentCount
            json["last_drink_timestamp"] = Date().timeIntervalSince1970

            if let out = try? JSONSerialization.data(withJSONObject: json, options: [.prettyPrinted, .sortedKeys]) {
                try? GuardianConfig.writeAtomicSecure(out, to: url, privateFile: true)
            }
            return currentCount
        }
    }

    private static func sanitizeSingleLineMarkdown(_ text: String) -> String {
        GuardianConfig.stripControlScalars(text)
            .replacingOccurrences(of: "|", with: "/")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    // MARK: - Obsidian Live Status & Daily Interstitial Log
    func updateLiveStatus(phase: String, intent: String, targetMinutes: Int, drinksCount: Int) {
        guard let url = config.liveFileURL,
              FileManager.default.fileExists(atPath: url.deletingLastPathComponent().path) else { return }

        let isFr = config.language == "fr"
        let stateLabel: String
        let callout: String
        switch phase {
        case "focus":
            stateLabel = isFr ? "⚡ Focus actif (\(targetMinutes)m)" : "⚡ Focus active (\(targetMinutes)m)"
            callout = "tip"
        case "stretch":
            stateLabel = isFr ? "✨ Pré-atterrissage (-5m)" : "✨ Wind-down (-5m)"
            callout = "tip"
        case "overtime":
            stateLabel = isFr ? "🛬 Mode Atterrissage" : "🛬 Landing overtime"
            callout = "warning"
        case "away":
            stateLabel = isFr ? "⏸️ Absence détectée" : "⏸️ Away detected"
            callout = "tip"
        case "pause":
            stateLabel = isFr ? "🌿 En pause" : "🌿 On a break"
            callout = "tip"
        case "lunch":
            stateLabel = isFr ? "🥕 Pause Déjeuner" : "🥕 Lunch break"
            callout = "tip"
        default:
            stateLabel = isFr ? "🐇 Lapin au repos" : "🐇 Bunny resting"
            callout = "tip"
        }

        let safeIntent = Self.sanitizeSingleLineMarkdown(intent)
        let intentLine = safeIntent.isEmpty ? (isFr ? "*(Libre)*" : "*(Free)*") : safeIntent
        let content: String
        if isFr {
            content = """
            > [!\(callout)] 🐇 Break Guardian V2 — En direct
            > 💧 **Eau :** \(drinksCount) verres &nbsp;|&nbsp; 🎯 **Intention :** \(intentLine)
            > **État :** \(stateLabel)
            """
        } else {
            content = """
            > [!\(callout)] 🐇 Break Guardian — Live Status
            > 💧 **Water:** \(drinksCount) glasses &nbsp;|&nbsp; 🎯 **Intent:** \(intentLine)
            > **Status:** \(stateLabel)
            """
        }
        guard !GuardianConfig.isSymlink(at: url) else { return }
        try? content.write(to: url, atomically: true, encoding: .utf8)
    }

    func appendDailySessionLog(minutes: Int, note: String) {
        let fmt = config.dailyLogFormat.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard fmt != "none", let dailyDir = config.dailyDirURL else { return }

        let cleanNote = Self.sanitizeSingleLineMarkdown(note)
        let tz = TimeZone.autoupdatingCurrent

        if fmt == "jsonl" {
            let fileURL = dailyDir.pathExtension.lowercased() == "jsonl"
                ? dailyDir
                : dailyDir.appendingPathComponent("sessions.jsonl")
            let obj: [String: Any] = [
                "timestamp": EventLogger.formatIsoTimestamp(Date(), timeZone: tz),
                "timezone": tz.identifier,
                "minutes": minutes,
                "note": cleanNote
            ]
            if let data = try? JSONSerialization.data(withJSONObject: obj, options: [.sortedKeys]),
               let line = String(data: data, encoding: .utf8) {
                GuardianConfig.appendLineSecure(
                    line,
                    to: fileURL,
                    headerIfNew: nil,
                    maxBytes: 5_000_000,
                    privateFile: true
                )
            }
            return
        }

        let today = Self.todayString()
        let timeFmt = DateFormatter()
        timeFmt.locale = Locale(identifier: "en_US_POSIX")
        timeFmt.timeZone = tz
        timeFmt.dateFormat = "HH:mm"
        let hhmm = timeFmt.string(from: Date())

        let entry = cleanNote.isEmpty
            ? "- `\(hhmm)` · **\(minutes) min** 🐇"
            : "- `\(hhmm)` · **\(minutes) min** — \(cleanNote)"

        if fmt == "markdown" {
            guard GuardianConfig.isSafeDestination(dailyDir), !GuardianConfig.isSymlink(at: dailyDir) else { return }
            let fileURL = dailyDir.appendingPathComponent("\(today).md")
            guard GuardianConfig.isSafeDestination(fileURL, allowedExtensions: ["md"]), !GuardianConfig.isSymlink(at: fileURL) else { return }
            var content = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? "# Break Guardian — \(today)\n"
            if !content.hasSuffix("\n") { content.append("\n") }
            content.append("\(entry)\n")
            if let data = content.data(using: .utf8) {
                try? GuardianConfig.writeAtomicSecure(data, to: fileURL, privateFile: false)
            }
            return
        }

        // Default "obsidian": append into existing YYYY-MM-DD-Daily.md under ### 🐇 Sessions Focus (Break Guardian)
        guard GuardianConfig.isSafeDestination(dailyDir),
              !GuardianConfig.isSymlink(at: dailyDir),
              FileManager.default.fileExists(atPath: dailyDir.path) else { return }
        let fileURL = dailyDir.appendingPathComponent("\(today)-Daily.md")
        guard GuardianConfig.isSafeDestination(fileURL, allowedExtensions: ["md"]),
              !GuardianConfig.isSymlink(at: fileURL),
              var content = try? String(contentsOf: fileURL, encoding: .utf8) else { return }

        let header = "### 🐇 Sessions Focus (Break Guardian)"
        if let range = content.range(of: header) {
            let afterHeader = content[range.upperBound...]
            if let nextLineBreak = afterHeader.firstIndex(of: "\n") {
                let insertPos = content.index(after: nextLineBreak)
                content.insert(contentsOf: "\(entry)\n", at: insertPos)
            } else {
                content.append("\n\(entry)\n")
            }
        } else if let debriefRange = content.range(of: "## 🌙 Débrief du Soir") {
            let block = "\(header)\n\(entry)\n\n"
            content.insert(contentsOf: block, at: debriefRange.lowerBound)
        } else {
            content.append("\n\(header)\n\(entry)\n")
        }

        if let data = content.data(using: .utf8) {
            try? GuardianConfig.writeAtomicSecure(data, to: fileURL, privateFile: false)
        }
    }

    // MARK: - Lunch Availability (11:30 - 14:00) & Gentle 13:00 Fallback
    private func resetLunchDayIfNeeded() {
        let today = Self.todayString()
        if lunchDate != today {
            lunchDate = today
            lunchDoneToday = false
            hadLunchBreakToday = false
            lunchSnoozedUntil = .distantPast
        }
    }

    func isLunchDoneToday() -> Bool {
        resetLunchDayIfNeeded()
        return lunchDoneToday || hadLunchBreakToday
    }

    func isLunchAvailableNow() -> Bool {
        resetLunchDayIfNeeded()
        if lunchDoneToday || hadLunchBreakToday { return false }
        let comps = Calendar.autoupdatingCurrent.dateComponents([.hour, .minute], from: Date())
        let mins = (comps.hour ?? 0) * 60 + (comps.minute ?? 0)
        return mins >= (11 * 60 + 30) && mins < (14 * 60)
    }

    func checkLunchPrompt() -> Bool {
        resetLunchDayIfNeeded()
        let now = Date()
        let cal = Calendar.autoupdatingCurrent
        let weekday = cal.component(.weekday, from: now) // 1=Sun, 7=Sat
        guard weekday >= 2 && weekday <= 6 else { return false }
        if lunchDoneToday || hadLunchBreakToday || now < lunchSnoozedUntil { return false }

        let comps = cal.dateComponents([.hour, .minute], from: now)
        let hour = comps.hour ?? 0
        let minute = comps.minute ?? 0

        if (hour == 11 && minute >= 45) || hour == 12 || hour == 13 {
            if idleSeconds() >= 1200 {
                hadLunchBreakToday = true
                return false
            }
        }

        let pastTrigger = (hour > config.lunchPromptHour) ||
                          (hour == config.lunchPromptHour && minute >= config.lunchPromptMinute)
        let beforeCutoff = hour < 15
        return pastTrigger && beforeCutoff
    }

    func markLunchDone() {
        resetLunchDayIfNeeded()
        lunchDoneToday = true
    }

    func snoozeLunch(minutes: Int = 30) {
        lunchSnoozedUntil = Date().addingTimeInterval(TimeInterval(minutes * 60))
    }

    static func todayString() -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = TimeZone.autoupdatingCurrent
        f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }
}
