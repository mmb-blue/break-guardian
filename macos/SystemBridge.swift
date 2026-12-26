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
    private var alarmGeneration: UInt64 = 0
    private var isAlarmRinging: Bool = false
    private var suppressCoreAudioUntilDrop: Bool = false
    private var suppressCoreAudioDeadline: Date = .distantPast
    private var pendingFadeItems: [DispatchWorkItem] = []
    private let waterQueue = DispatchQueue(label: "breakGuardian.waterState")
    private let sessionQueue = DispatchQueue(label: "breakGuardian.sessionState")
    private var musicPrefEnabled: Bool

    // MediaRemote dynamic symbols
    private let mediaRemoteHandle: UnsafeMutableRawPointer?
    private typealias MRIsPlayingFn = @convention(c) (DispatchQueue, @escaping (Bool) -> Void) -> Void
    private typealias MRNowPlayingPIDFn = @convention(c) (DispatchQueue, @escaping (Int32) -> Void) -> Void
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
    private func coreAudioMusicState(configuredOnly: Bool = false) -> (configuredPresent: Bool, anyRunning: Bool)? {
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

        let configuredBundle = config.musicAppBundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        var musicBundles: Set<String> = configuredOnly ? [] : [
            "com.spotify.client",
            "com.apple.Music"
        ]
        if !configuredBundle.isEmpty {
            musicBundles.insert(configuredBundle)
        }
        guard !musicBundles.isEmpty else { return (false, false) }

        var configuredPresent = false
        var anyRunning = false

        for procID in procs {
            var bidAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyBundleID,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var bidRef: Unmanaged<CFString>?
            var bidSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
            guard AudioObjectGetPropertyData(procID, &bidAddr, 0, nil, &bidSize, &bidRef) == noErr,
                  let bundleID = bidRef?.takeRetainedValue() as String?,
                  musicBundles.contains(bundleID) else { continue }

            if !configuredBundle.isEmpty && bundleID == configuredBundle {
                configuredPresent = true
            }

            var outAddr = AudioObjectPropertyAddress(
                mSelector: kAudioProcessPropertyIsRunningOutput,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            var isOut: UInt32 = 0
            var outSize = UInt32(MemoryLayout<UInt32>.size)
            if AudioObjectGetPropertyData(procID, &outAddr, 0, nil, &outSize, &isOut) == noErr,
               isOut != 0 {
                anyRunning = true
            }
        }
        return (configuredPresent, anyRunning)
    }

    func checkIsMediaPlaying(completion: @escaping (Bool) -> Void) {
        if #available(macOS 14.2, *), let ca = coreAudioMusicState() {
            volumeLock.lock()
            let suppressed: Bool
            if !ca.anyRunning {
                suppressCoreAudioUntilDrop = false
                suppressed = false
            } else if suppressCoreAudioUntilDrop && Date() < suppressCoreAudioDeadline {
                suppressed = true
            } else {
                suppressCoreAudioUntilDrop = false
                suppressed = false
            }
            volumeLock.unlock()

            let effective = ca.anyRunning && !suppressed
            DispatchQueue.main.async {
                completion(effective)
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
        volumeLock.lock()
        if command == 0 {
            suppressCoreAudioUntilDrop = false
            suppressCoreAudioDeadline = .distantPast
        } else if command == 1 {
            suppressCoreAudioUntilDrop = true
            suppressCoreAudioDeadline = Date().addingTimeInterval(75)
        }
        volumeLock.unlock()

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
        alarmGeneration &+= 1
        isAlarmRinging = false
        pendingFadeItems.forEach { $0.cancel() }
        pendingFadeItems.removeAll()
        return fadeGeneration
    }

    private func isConfiguredMusicAppNowPlaying(completion: @escaping (Bool) -> Void) {
        let bundleId = config.musicAppBundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !bundleId.isEmpty else {
            DispatchQueue.main.async { completion(false) }
            return
        }
        let runningPIDs = Set(
            NSWorkspace.shared.runningApplications
                .filter { $0.bundleIdentifier == bundleId }
                .map { $0.processIdentifier }
        )
        guard !runningPIDs.isEmpty else {
            DispatchQueue.main.async { completion(false) }
            return
        }
        if #available(macOS 14.2, *), let ca = coreAudioMusicState(configuredOnly: true), ca.configuredPresent {
            DispatchQueue.main.async { completion(true) }
            return
        }
        guard let handle = mediaRemoteHandle,
              let sym = dlsym(handle, "MRMediaRemoteGetNowPlayingApplicationPID") else {
            DispatchQueue.main.async { completion(false) }
            return
        }
        let fn = unsafeBitCast(sym, to: MRNowPlayingPIDFn.self)
        fn(DispatchQueue.global(qos: .userInitiated)) { pid in
            let matches = pid > 0 && runningPIDs.contains(pid_t(pid))
            DispatchQueue.main.async {
                completion(matches)
            }
        }
    }

    private func playConfiguredOrWarmup(onWarmupNeeded: ((String) -> Void)?) {
        let bundleId = config.musicAppBundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard GuardianConfig.isValidBundleId(bundleId) else { return }

        isConfiguredMusicAppNowPlaying { [weak self] isNowPlaying in
            guard let self = self else { return }
            if isNowPlaying {
                self.checkIsMediaPlaying { playing in
                    if !playing {
                        self.sendMediaCommand(0) // kMRPlay only when configured player owns NowPlaying
                    }
                }
                return
            }
            if bundleId == "com.apple.Music" || bundleId == "com.spotify.client" {
                self.openMusicApp(activate: false)
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.8) { [weak self] in
                    _ = self?.runOsascript("tell application id \"\(bundleId)\" to play")
                }
                return
            }
            // Never call openMusicApp when already running (it triggers macOS reopen & raises the window).
            let alreadyRunning = !NSWorkspace.shared.runningApplications
                .filter { $0.bundleIdentifier == bundleId }
                .isEmpty
            if !alreadyRunning {
                self.openMusicApp(activate: false)
            }
            let appName = self.config.musicAppName.isEmpty ? bundleId : self.config.musicAppName
            onWarmupNeeded?(appName)
        }
    }

    func startMusicIfEnabled(_ enabled: Bool, onWarmupNeeded: ((String) -> Void)? = nil) {
        volumeLock.lock()
        savedVolumeBeforeDuck = nil
        _ = cancelPendingFadesLocked()
        volumeLock.unlock()

        guard enabled else { return }
        playConfiguredOrWarmup(onWarmupNeeded: onWarmupNeeded)
    }

    func toggleMusicPlayPause(wantPlaying: Bool, onWarmupNeeded: ((String) -> Void)? = nil) {
        let bundleId = config.musicAppBundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !bundleId.isEmpty else { return }
        if wantPlaying {
            playConfiguredOrWarmup(onWarmupNeeded: onWarmupNeeded)
        } else {
            isConfiguredMusicAppNowPlaying { [weak self] isNowPlaying in
                if isNowPlaying {
                    self?.sendMediaCommand(1) // kMRPause
                }
            }
        }
    }

    @available(macOS 14.2, *)
    private func isOtherAudioOutputRunning() -> Bool {
        var listAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyProcessObjectList,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &listAddr, 0, nil, &size) == noErr,
              size > 0 else { return false }

        let count = Int(size) / MemoryLayout<AudioObjectID>.size
        var procs = [AudioObjectID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &listAddr, 0, nil, &size, &procs) == noErr else {
            return false
        }

        let configuredBundle = config.musicAppBundleId.trimmingCharacters(in: .whitespacesAndNewlines)
        var ignoredBundles: Set<String> = [
            "com.spotify.client",
            "com.apple.Music",
            "com.mmbblue.breakguardian"
        ]
        if let ownId = Bundle.main.bundleIdentifier, !ownId.isEmpty {
            ignoredBundles.insert(ownId)
        }
        if !configuredBundle.isEmpty {
            ignoredBundles.insert(configuredBundle)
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
            let bundleID: String
            if AudioObjectGetPropertyData(procID, &bidAddr, 0, nil, &bidSize, &bidRef) == noErr,
               let resolved = bidRef?.takeRetainedValue() as String? {
                bundleID = resolved
            } else {
                bundleID = ""
            }
            if !ignoredBundles.contains(bundleID) {
                return true
            }
        }
        return false
    }

    private func detectOtherAudioOutputRunning() -> Bool {
        if #available(macOS 14.2, *) {
            return isOtherAudioOutputRunning()
        }
        return false
    }

    static func alarmVolumeDecision(
        muted: Bool,
        currentVolume: Int?,
        overrideRestoreVolume: Int?,
        alarmVolume: Int,
        otherAudioRunning: Bool
    ) -> (shouldRing: Bool, targetAlarmVolume: Int?, restoreVolume: Int?) {
        // Respect explicit system mute: never unmute macOS or blast a silent video.
        if muted {
            return (false, nil, nil)
        }
        let restoreTarget = overrideRestoreVolume ?? currentVolume
        // Respect volume 0 when Break Guardian did not itself fade down from a positive level.
        if let restore = restoreTarget, restore <= 0 {
            return (false, nil, nil)
        }
        if restoreTarget == nil && (currentVolume ?? 0) <= 0 {
            return (false, nil, nil)
        }
        // If another app (e.g. browser video) is outputting audio, never boost system volume to alarmVolume.
        if otherAudioRunning {
            let safeVol: Int?
            if let restore = overrideRestoreVolume, let cur = currentVolume, cur < restore {
                safeVol = restore
            } else {
                safeVol = nil
            }
            return (true, safeVol, overrideRestoreVolume)
        }
        let alarmFloor = max(restoreTarget ?? 0, alarmVolume)
        let raised = currentVolume != nil && alarmFloor > (currentVolume ?? 0)
        return (true, raised ? alarmFloor : nil, restoreTarget)
    }

    func startStretchFadeOut(remainingSeconds: Int) {
        volumeLock.lock()
        let alreadyDucked = savedVolumeBeforeDuck != nil
        volumeLock.unlock()
        guard !alreadyDucked else { return }

        checkIsMediaPlaying { [weak self] playing in
            guard let self = self, playing else { return }
            DispatchQueue.global(qos: .utility).async { [weak self] in
                guard let self = self,
                      let audio = self.readOutputAudioState(),
                      !audio.muted,
                      audio.volume > 0 else { return }
                let current = audio.volume

                self.volumeLock.lock()
                if self.savedVolumeBeforeDuck != nil {
                    self.volumeLock.unlock()
                    return
                }
                self.savedVolumeBeforeDuck = current
                let gen = self.cancelPendingFadesLocked()

                let totalDuration = TimeInterval(max(12, min(remainingSeconds, 300)))
                let stepCount = min(10, max(4, current))
                var items: [(TimeInterval, DispatchWorkItem)] = []
                for idx in 1...stepCount {
                    let progress = Double(idx) / Double(stepCount)
                    let targetVol = idx == stepCount ? 0 : max(0, Int(round(Double(current) * (1.0 - progress))))
                    let delay = totalDuration * progress
                    let item = DispatchWorkItem { [weak self] in
                        guard let self = self else { return }
                        self.volumeLock.lock()
                        let valid = (self.fadeGeneration == gen && self.savedVolumeBeforeDuck != nil && !self.isAlarmRinging)
                        self.volumeLock.unlock()
                        if valid, self.readOutputAudioState()?.muted != true {
                            self.setOutputVolume(targetVol)
                        }
                    }
                    items.append((delay, item))
                    self.pendingFadeItems.append(item)
                }
                self.volumeLock.unlock()

                for (delay, item) in items {
                    DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay, execute: item)
                }
            }
        }
    }

    func completeLandingFadeOut() {
        checkIsMediaPlaying { [weak self] playing in
            guard let self = self else { return }
            DispatchQueue.global(qos: .utility).async { [weak self] in
                guard let self = self else { return }
                let preAudio = self.readOutputAudioState()
                let isMuted = preAudio?.muted ?? false
                let current = preAudio?.volume ?? 0

                self.volumeLock.lock()
                let saved = self.savedVolumeBeforeDuck ?? (isMuted ? nil : preAudio?.volume)
                self.savedVolumeBeforeDuck = saved
                let gen = self.cancelPendingFadesLocked()
                self.volumeLock.unlock()

                if playing && !isMuted && current > 0 {
                    // Quick smooth tail down to 0 if block ended before stretch steps finished
                    let steps = [(0.0, max(0, current / 2)), (0.45, 0)]
                    var items: [(TimeInterval, DispatchWorkItem)] = []
                    self.volumeLock.lock()
                    for (delay, vol) in steps {
                        let item = DispatchWorkItem { [weak self] in
                            guard let self = self else { return }
                            self.volumeLock.lock()
                            let valid = (self.fadeGeneration == gen)
                            self.volumeLock.unlock()
                            if valid, self.readOutputAudioState()?.muted != true {
                                self.setOutputVolume(vol)
                            }
                        }
                        items.append((delay, item))
                        self.pendingFadeItems.append(item)
                    }
                    self.volumeLock.unlock()
                    for (delay, item) in items {
                        DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + delay, execute: item)
                    }
                }

                let finishDelay: TimeInterval = (playing && !isMuted && current > 0) ? 0.95 : 0.05
                DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + finishDelay) { [weak self] in
                    guard let self = self else { return }
                    self.volumeLock.lock()
                    let stillSameGen = (self.fadeGeneration == gen)
                    let restoreVol = self.savedVolumeBeforeDuck
                    self.savedVolumeBeforeDuck = nil
                    self.volumeLock.unlock()
                    guard stillSameGen else { return }

                    if playing {
                        self.sendMediaCommand(1) // kMRPause at 0 volume
                    }
                    self.ringDecoupledAlarm(
                        doubleSalve: false,
                        resumeMusicAfter: false,
                        overrideRestoreVolume: restoreVol
                    )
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
            guard let self = self, self.readOutputAudioState()?.muted != true else { return }
            self.setOutputVolume(vol)
        }
    }

    func stopMusicAndRestoreVolumeForBreak(musicWasEnabled: Bool) {
        checkIsMediaPlaying { [weak self] playing in
            guard let self = self else { return }
            if playing {
                self.sendMediaCommand(1) // kMRPause
            } else if musicWasEnabled {
                self.isConfiguredMusicAppNowPlaying { [weak self] isNowPlaying in
                    if isNowPlaying {
                        self?.sendMediaCommand(1)
                    }
                }
            }
        }
        volumeLock.lock()
        let saved = savedVolumeBeforeDuck
        savedVolumeBeforeDuck = nil
        _ = cancelPendingFadesLocked()
        volumeLock.unlock()

        if let vol = saved {
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + 0.5) { [weak self] in
                guard let self = self, self.readOutputAudioState()?.muted != true else { return }
                self.setOutputVolume(vol)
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
        pauseMusicForChimeAndRing(doubleSalve: true, resumeIfPaused: true, onPausedResult: nil)
    }

    func playStillThereChime(onMusicPaused: ((Bool) -> Void)? = nil) {
        pauseMusicForChimeAndRing(doubleSalve: true, resumeIfPaused: false, onPausedResult: onMusicPaused)
    }

    func resumeMusicAfterChimeIfNeeded(_ shouldResume: Bool) {
        guard shouldResume else { return }
        isConfiguredMusicAppNowPlaying { [weak self] isNowPlaying in
            if isNowPlaying {
                self?.sendMediaCommand(0) // kMRPlay
            }
        }
    }

    private func pauseMusicForChimeAndRing(doubleSalve: Bool, resumeIfPaused: Bool, onPausedResult: ((Bool) -> Void)?) {
        guard !isMicrophoneInUse() else {
            DispatchQueue.main.async { onPausedResult?(false) }
            return
        }
        checkIsMediaPlaying { [weak self] playing in
            guard let self = self else { return }
            if playing {
                self.sendMediaCommand(1) // kMRPause so chime rings cleanly on isolated alert channel
                onPausedResult?(true)
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.30) { [weak self] in
                    self?.ringDecoupledAlarm(doubleSalve: doubleSalve, resumeMusicAfter: resumeIfPaused)
                }
            } else {
                onPausedResult?(false)
                self.ringDecoupledAlarm(doubleSalve: doubleSalve, resumeMusicAfter: false)
            }
        }
    }

    private func ringDecoupledAlarm(doubleSalve: Bool, resumeMusicAfter: Bool, overrideRestoreVolume: Int? = nil) {
        guard !isMicrophoneInUse() else { return }
        DispatchQueue.global(qos: .utility).async { [weak self] in
            guard let self = self else { return }
            let preAudio = self.readOutputAudioState()
            let decision = Self.alarmVolumeDecision(
                muted: preAudio?.muted ?? false,
                currentVolume: preAudio?.volume,
                overrideRestoreVolume: overrideRestoreVolume,
                alarmVolume: self.config.alarmVolume,
                otherAudioRunning: self.detectOtherAudioOutputRunning()
            )
            guard decision.shouldRing else {
                if resumeMusicAfter {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                        self?.resumeMusicAfterChimeIfNeeded(true)
                    }
                }
                return
            }

            self.volumeLock.lock()
            self.alarmGeneration &+= 1
            let myAlarmGen = self.alarmGeneration
            self.isAlarmRinging = true
            self.volumeLock.unlock()

            if let targetVol = decision.targetAlarmVolume {
                self.setOutputVolume(targetVol)
            }

            DispatchQueue.main.async { [weak self] in
                self?.playGentleChime(doubleSalve: doubleSalve)
            }

            let chimeDuration: TimeInterval = doubleSalve ? 3.15 : 1.75
            DispatchQueue.global(qos: .utility).asyncAfter(deadline: .now() + chimeDuration) { [weak self] in
                guard let self = self else { return }
                self.volumeLock.lock()
                let stillValid = (self.alarmGeneration == myAlarmGen)
                self.isAlarmRinging = false
                self.volumeLock.unlock()
                if stillValid, let restoreVol = decision.restoreVolume,
                   self.readOutputAudioState()?.muted != true {
                    self.setOutputVolume(restoreVol)
                }
                if resumeMusicAfter {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
                        self?.resumeMusicAfterChimeIfNeeded(true)
                    }
                }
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

            // Pure Submarine alert for all alarms (single at landing 00:00, double for 3m pause & check-in)
            var schedule: [(TimeInterval, [String], Float)] = [
                (0.0, ["Submarine", "Hero", "Ping"], 1.0)
            ]
            if doubleSalve {
                schedule.append((1.45, ["Submarine", "Hero", "Ping"], 1.0))
            }

            for (delay, candidates, noteVol) in schedule {
                let playNote = { [weak self] in
                    guard let self = self,
                          self.chimeGeneration == gen,
                          !self.isMicrophoneInUse(),
                          let sound = self.resolveSystemSound(candidates) else { return }
                    sound.volume = noteVol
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

    static func parseVolumeSettingsOutput(_ raw: String?) -> (volume: Int, muted: Bool)? {
        guard let raw = raw else { return nil }
        let parts = raw.split(separator: ",").map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
        guard parts.count >= 2, let vol = Int(parts[0]) else { return nil }
        let muted = parts[1].lowercased() == "true"
        return (max(0, min(100, vol)), muted)
    }

    private func readOutputAudioState() -> (volume: Int, muted: Bool)? {
        let out = runOsascript("set vs to get volume settings\nreturn (output volume of vs as string) & \",\" & (output muted of vs as string)")
        return Self.parseVolumeSettingsOutput(out)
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

    func lastDrinkTimestampMs() -> Double {
        waterQueue.sync {
            let today = Self.todayString()
            let url = config.waterFileURL
            guard let data = try? Data(contentsOf: url),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  (json["date"] as? String) == today,
                  let ts = (json["last_drink_timestamp"] as? NSNumber)?.doubleValue,
                  ts.isFinite, ts > 0 else {
                return 0
            }
            return floor(ts * 1000.0)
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

    // MARK: - Live Session Persistence (Survives App Updates & Restarts)
    private var sessionStateURL: URL {
        config.waterFileURL.deletingLastPathComponent().appendingPathComponent("session_state.json")
    }

    func saveSessionState(_ snapshot: [String: Any]) {
        sessionQueue.async { [url = sessionStateURL] in
            guard !GuardianConfig.isSymlink(at: url) else { return }
            var payload = snapshot
            payload["savedAtMs"] = Int64(Date().timeIntervalSince1970 * 1000)
            payload["lunchDate"] = Self.todayString()
            if let out = try? JSONSerialization.data(withJSONObject: payload, options: [.prettyPrinted, .sortedKeys]) {
                try? GuardianConfig.writeAtomicSecure(out, to: url, privateFile: true)
            }
        }
    }

    func loadSessionState() -> [String: Any]? {
        sessionQueue.sync {
            let url = sessionStateURL
            guard !GuardianConfig.isSymlink(at: url),
                  let data = try? Data(contentsOf: url),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
                return nil
            }
            if (json["lunchDate"] as? String) == Self.todayString(),
               (json["lunchDoneToday"] as? Bool) == true {
                markLunchDone()
            }
            guard let savedAtMs = (json["savedAtMs"] as? NSNumber)?.doubleValue else {
                return nil
            }
            let ageMs = (Date().timeIntervalSince1970 * 1000) - savedAtMs
            guard ageMs >= 0 && ageMs <= 6 * 3600 * 1000 else {
                return nil
            }
            return json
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
        case "free":
            stateLabel = isFr ? "🦊 Mode Compagnon (Libre)" : "🦊 Companion mode (Free)"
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

        // "obsidian": auto-detect YYYY-MM-DD-Daily.md or standard YYYY-MM-DD.md (create YYYY-MM-DD.md if absent)
        guard GuardianConfig.isSafeDestination(dailyDir),
              !GuardianConfig.isSymlink(at: dailyDir),
              FileManager.default.fileExists(atPath: dailyDir.path) else { return }
        let dailySuffixedURL = dailyDir.appendingPathComponent("\(today)-Daily.md")
        let standardURL = dailyDir.appendingPathComponent("\(today).md")
        let fileURL: URL
        var content: String
        if FileManager.default.fileExists(atPath: dailySuffixedURL.path) {
            fileURL = dailySuffixedURL
            guard GuardianConfig.isSafeDestination(fileURL, allowedExtensions: ["md"]),
                  !GuardianConfig.isSymlink(at: fileURL),
                  let existing = try? String(contentsOf: fileURL, encoding: .utf8) else { return }
            content = existing
        } else {
            fileURL = standardURL
            guard GuardianConfig.isSafeDestination(fileURL, allowedExtensions: ["md"]),
                  !GuardianConfig.isSymlink(at: fileURL) else { return }
            content = (try? String(contentsOf: fileURL, encoding: .utf8)) ?? "# \(today)\n"
        }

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
            if !content.hasSuffix("\n") { content.append("\n") }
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
        let beforeCutoff = hour < 14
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
