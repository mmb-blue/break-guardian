import AppKit
import Foundation
import UniformTypeIdentifiers
import WebKit

enum LocalWebViewGuard {
    static let allowedMoods: Set<String> = [
        "sleep", "listening", "focus", "tired", "free", "free_tired", "meeting", "stretch", "overtime", "overtime_tired",
        "away", "pause", "pause_ready", "happy", "drink", "lunch",
        "chill", "pet", "water", "drinking", "impatient", "groom", "play_star"
    ]
    static let allowedSpecies: Set<String> = ["bunny", "fox"]
    static let allowedFocusPhases: Set<String> = ["focus", "stretch", "overtime"]
    static let allowedCompanionPhases: Set<String> = [
        "sleep", "focus", "free", "stretch", "overtime", "pause", "pause_ready",
        "interstitial", "away", "lunch", "meeting"
    ]

    static func sanitizedSpecies(_ raw: Any?) -> String {
        guard let str = raw as? String, allowedSpecies.contains(str) else { return "bunny" }
        return str
    }

    static func sanitizedCompanionPhase(_ raw: Any?, fallback: String) -> String {
        guard let str = raw as? String, allowedCompanionPhases.contains(str) else { return fallback }
        return str
    }

    static func configureTransparentBackground(_ webView: WKWebView) {
        webView.underPageBackgroundColor = .clear
        let key = "drawsBackground"
        if webView.responds(to: NSSelectorFromString("_setDrawsBackground:")) || webView.responds(to: NSSelectorFromString("setDrawsBackground:")) {
            webView.setValue(false, forKey: key)
        }
    }

    static func uiDirectoryURL() -> URL? {
        let bundleName = "BreakGuardian_BreakGuardian.bundle"
        let candidates: [URL?] = [
            Bundle.main.resourceURL?.appendingPathComponent(bundleName),
            Bundle.main.bundleURL.appendingPathComponent(bundleName),
            Bundle.main.resourceURL,
            Bundle.main.bundleURL
        ]
        for case let candidate? in candidates {
            if let bundle = Bundle(url: candidate),
               let ui = bundle.url(forResource: "ui", withExtension: nil) {
                return ui.standardizedFileURL.resolvingSymlinksInPath()
            }
            let directUI = candidate.appendingPathComponent("ui")
            if FileManager.default.fileExists(atPath: directUI.appendingPathComponent("index.html").path) {
                return directUI.standardizedFileURL.resolvingSymlinksInPath()
            }
        }
        if let mainUI = Bundle.main.url(forResource: "ui", withExtension: nil) {
            return mainUI.standardizedFileURL.resolvingSymlinksInPath()
        }
        return Bundle.module.url(forResource: "ui", withExtension: nil)?.standardizedFileURL.resolvingSymlinksInPath()
    }

    static func isAllowedNavigation(_ url: URL?) -> Bool {
        guard let url = url, url.isFileURL,
              let uiDir = uiDirectoryURL() else {
            return false
        }
        let targetPath = url.standardizedFileURL.resolvingSymlinksInPath().path
        let rootPath = uiDir.path.hasSuffix("/") ? uiDir.path : uiDir.path + "/"
        return targetPath.hasPrefix(rootPath)
    }
}

final class IslandWebView: WKWebView {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        return true
    }

    override func performKeyEquivalent(with event: NSEvent) -> Bool {
        let flags = event.modifierFlags.intersection(.deviceIndependentFlagsMask)
        if flags.contains(.command), !flags.contains(.control), !flags.contains(.option),
           let key = event.charactersIgnoringModifiers?.lowercased() {
            switch key {
            case "a":
                if NSApp.sendAction(#selector(NSText.selectAll(_:)), to: nil, from: self) { return true }
            case "c":
                if NSApp.sendAction(#selector(NSText.copy(_:)), to: nil, from: self) { return true }
            case "x":
                if NSApp.sendAction(#selector(NSText.cut(_:)), to: nil, from: self) { return true }
            case "v":
                if NSApp.sendAction(#selector(NSText.paste(_:)), to: nil, from: self) { return true }
            case "z":
                let action = flags.contains(.shift) ? Selector(("redo:")) : Selector(("undo:"))
                if NSApp.sendAction(action, to: nil, from: self) { return true }
            default:
                break
            }
        }
        return super.performKeyEquivalent(with: event)
    }
}

final class IslandPanel: NSPanel {
    var allowsKeyFocus: Bool = false

    override var canBecomeKey: Bool {
        return allowsKeyFocus
    }

    override var canBecomeMain: Bool {
        return false
    }
}

final class IslandWindowController: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    private let panel: IslandPanel
    private let webView: WKWebView
    private let bridge: SystemBridge
    private var config: GuardianConfig
    private let logger: EventLogger
    private let updater = AppUpdater()

    private var selectedScreenIndex: Int = 0
    private var currentWidth: CGFloat = 256
    private var currentHeight: CGFloat = 40
    private var currentAnchorX: CGFloat?
    private var isExpanded: Bool = false
    private var lastExpandedAt: Date = .distantPast

    private static let topOverlayLevel = NSWindow.Level(rawValue: Int(CGWindowLevelForKey(.popUpMenuWindow)) + 1)
    private static let freeAutoSleepIdleSeconds = 3600

    private var activeIntent: String = ""
    private var activeTargetMinutes: Int = 50
    private var activePhase: String = "sleep"
    private var awayTriggeredForBlock: Bool = false
    private var stillThereActive: Bool = false
    private var stillThereStartedAt: Date?
    private var stillThereIdleAtPrompt: Int = 0
    private var craftModeForBlock: Bool = false
    private var musicPausedForStillThere: Bool = false
    private var expandOnNextLoad: Bool = false
    private var setupPending: Bool
    private var isModalPickerOpen: Bool = false
    private var idleWatchResetAt: Date = .distantPast
    private var lastReportedFreeIdle: Int = 0
    private var freeWakeCheckCounter: Int = 0
    private var lastMicInUse: Bool = false
    private var lunchPromptLoggedForDay: String = ""
    private var pendingRestoredSession: [String: Any]?
    private var lastUpdateCheckAt: Date?
    private var bootUpdateRetryPending: Bool = false
    private var isAutoUpdateCheckInFlight: Bool = false

    private var statusTimer: Timer?
    private var hoverWatchTimer: Timer?
    private var proximityTimer: Timer?
    private var outsideHoverTicks: Int = 0
    private var insidePillTicks: Int = 0
    private var lastWakeState: Bool = false
    private var requireExitAfterCollapse: Bool = false
    private var expandRevealToken: Int = 0
    private var sleepStartedAt: Date?
    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private let companion = CompanionWindowController()

    init(config: GuardianConfig, bridge: SystemBridge, logger: EventLogger? = nil, needsSetup: Bool = false) {
        self.config = config
        self.bridge = bridge
        self.logger = logger ?? EventLogger(logPath: config.eventLogFile, jsonlPath: config.eventJsonlFile)
        self.setupPending = needsSetup
        if var restored = bridge.loadSessionState() {
            var rPhase = restored["phase"] as? String ?? "sleep"
            let rCraft = restored["craftModeForBlock"] as? Bool ?? false
            let savedAtMs = (restored["savedAtMs"] as? NSNumber)?.doubleValue ?? 0
            if rPhase == "free", !rCraft, savedAtMs > 0,
               (Date().timeIntervalSince1970 * 1000.0 - savedAtMs) >= Double(Self.freeAutoSleepIdleSeconds * 1000) {
                rPhase = "sleep"
                restored["phase"] = "sleep"
                restored["companionOut"] = false
                restored["companionOutBeforeFree"] = NSNull()
                restored["focusSecondsSinceBreak"] = 0
            }
            self.pendingRestoredSession = restored
            let allowedPhases: Set<String> = ["sleep", "focus", "free", "stretch", "overtime", "pause", "interstitial", "away"]
            if allowedPhases.contains(rPhase) {
                self.activePhase = rPhase
            }
            if rPhase == "pause" {
                self.activeIntent = String((restored["pauseIntent"] as? String ?? "").prefix(240))
            } else {
                self.activeIntent = String((restored["intent"] as? String ?? "").prefix(240))
            }
            if let targetSec = (restored["targetSeconds"] as? NSNumber)?.intValue, targetSec >= 60 {
                self.activeTargetMinutes = max(1, Int(round(Double(targetSec) / 60.0)))
            }
            self.craftModeForBlock = rCraft
        }

        let initialRect = NSRect(x: 0, y: 0, width: 256, height: 40)
        self.panel = IslandPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        let wkConfig = WKWebViewConfiguration()
        let contentController = WKUserContentController()
        wkConfig.userContentController = contentController

        self.webView = IslandWebView(frame: initialRect, configuration: wkConfig)
        super.init()

        contentController.add(WeakScriptMessageHandler(self), name: "guardian")
        webView.navigationDelegate = self
        LocalWebViewGuard.configureTransparentBackground(webView)
        webView.autoresizingMask = [.width, .height]

        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = Self.topOverlayLevel
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.acceptsMouseMovedEvents = true
        panel.isMovableByWindowBackground = false
        panel.contentView = webView

        loadUI()
        repositionPanel(animated: false)
        setupClickOutsideMonitors()

        companion.onDockRequested = { [weak self] in
            guard let self = self else { return }
            self.logger.log(source: .user, event: "COMPANION_IN", mode: self.activePhase, details: "trigger=companion_click")
            DispatchQueue.main.async {
                self.webView.evaluateJavaScript("window.BreakGuardianHost && window.BreakGuardianHost.setCompanionOut(false);", completionHandler: nil)
            }
            self.companion.hide()
        }
        companion.onFoxDrinkRequested = { [weak self] in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.webView.evaluateJavaScript("window.BreakGuardianHost && window.BreakGuardianHost.triggerWaterFromCompanion();", completionHandler: nil)
            }
        }
        companion.onFoxDrinkDone = { [weak self] seq in
            guard let self = self else { return }
            DispatchQueue.main.async {
                self.webView.callAsyncJavaScript(
                    "window.BreakGuardianHost && window.BreakGuardianHost.notifyFoxDrinkDone(seq);",
                    arguments: ["seq": seq],
                    in: nil,
                    in: .page,
                    completionHandler: nil
                )
            }
        }

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemWillSleep),
            name: NSWorkspace.willSleepNotification,
            object: nil
        )
        NSWorkspace.shared.notificationCenter.addObserver(
            self,
            selector: #selector(systemDidWake),
            name: NSWorkspace.didWakeNotification,
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        NSWorkspace.shared.notificationCenter.removeObserver(self)
        statusTimer?.invalidate()
        hoverWatchTimer?.invalidate()
        proximityTimer?.invalidate()
        if let m = globalMouseMonitor { NSEvent.removeMonitor(m) }
        if let m = localMouseMonitor { NSEvent.removeMonitor(m) }
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "guardian")
    }

    private func loadUI() {
        if let uiDir = LocalWebViewGuard.uiDirectoryURL() {
            let indexURL = uiDir.appendingPathComponent("index.html")
            webView.loadFileURL(indexURL, allowingReadAccessTo: uiDir)
        }
    }

    func show(expandOnFirstOpen: Bool = false) {
        expandOnNextLoad = expandOnFirstOpen
        panel.level = isModalPickerOpen ? .floating : Self.topOverlayLevel
        panel.orderFrontRegardless()
        startBackgroundMonitor()
        startProximityWatch()
        DispatchQueue.main.asyncAfter(deadline: .now() + 5.0) { [weak self] in
            self?.runSilentUpdateCheck(isBoot: true)
        }
    }

    private func runSilentUpdateCheck(isBoot: Bool = false) {
        guard !isAutoUpdateCheckInFlight else { return }
        if updater.status.state == "installing" { return }
        isAutoUpdateCheckInFlight = true
        lastUpdateCheckAt = Date()
        if !isBoot {
            bootUpdateRetryPending = false
        }
        updater.checkForUpdates(silent: true) { [weak self] _ in
            guard let self = self else { return }
            self.isAutoUpdateCheckInFlight = false
            if isBoot {
                self.bootUpdateRetryPending = !self.updater.lastCheckSucceeded
            } else if self.updater.lastCheckSucceeded {
                self.bootUpdateRetryPending = false
            }
            self.pushHostState(triggerLunch: false)
        }
    }

    func openCardFromHost() {
        DispatchQueue.main.async { [weak self] in
            self?.webView.evaluateJavaScript("window.BreakGuardianHost && window.BreakGuardianHost.openFromHost();", completionHandler: nil)
        }
    }

    private func setupClickOutsideMonitors() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.leftMouseDown, .rightMouseDown]) { [weak self] _ in
            self?.collapseIfClickedOutside()
        }
        localMouseMonitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown]) { [weak self] event in
            guard let self = self, self.isExpanded else { return event }
            if event.window != self.panel && event.window != self.companion.panelWindow {
                self.collapseFromHost()
            }
            return event
        }
    }

    private func collapseIfClickedOutside() {
        guard isExpanded, !isModalPickerOpen else { return }
        let loc = NSEvent.mouseLocation
        if !panel.frame.contains(loc) && !(companion.isVisible && companion.panelWindow.frame.contains(loc)) {
            collapseFromHost()
        }
    }

    private func collapseFromHost() {
        guard !stillThereActive, !isModalPickerOpen else { return }
        DispatchQueue.main.async { [weak self] in
            self?.webView.evaluateJavaScript("window.BreakGuardianHost && window.BreakGuardianHost.collapse();", completionHandler: nil)
        }
    }

    private func startHoverWatch() {
        hoverWatchTimer?.invalidate()
        outsideHoverTicks = 0
        hoverWatchTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
            guard let self = self, self.isExpanded else {
                self?.stopHoverWatch()
                return
            }
            if self.isModalPickerOpen || Date().timeIntervalSince(self.lastExpandedAt) < 0.35 {
                self.outsideHoverTicks = 0
                return
            }
            let loc = NSEvent.mouseLocation
            let paddedFrame = self.panel.frame.insetBy(dx: -12, dy: -12)
            if paddedFrame.contains(loc) {
                self.outsideHoverTicks = 0
            } else {
                self.outsideHoverTicks += 1
                if self.outsideHoverTicks >= 2 { // ~300ms outside
                    self.stopHoverWatch()
                    DispatchQueue.main.async {
                        self.webView.evaluateJavaScript("window.BreakGuardianHost && window.BreakGuardianHost.collapseIfNotTyping();", completionHandler: nil)
                    }
                }
            }
        }
    }

    private func startProximityWatch() {
        proximityTimer?.invalidate()
        proximityTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            // Fast wake-up (~0.5s) when fox is curled up asleep in Free mode and the user returns
            if self.activePhase == "free",
               !self.craftModeForBlock,
               self.lastReportedFreeIdle >= self.config.idlePauseSeconds {
                self.freeWakeCheckCounter += 1
                if self.freeWakeCheckCounter >= 10 {
                    self.freeWakeCheckCounter = 0
                    if self.bridge.idleSeconds() < 5 {
                        self.lastReportedFreeIdle = 0
                        self.pushHostState(triggerLunch: false)
                    }
                }
            } else {
                self.freeWakeCheckCounter = 0
            }

            guard !self.isExpanded, let screen = self.currentScreen() else { return }
            let loc = NSEvent.mouseLocation
            // Only track when cursor is on this screen's horizontal span
            guard loc.x >= screen.frame.minX && loc.x <= screen.frame.maxX else {
                self.pushProximityIfChanged(wake: false)
                self.insidePillTicks = 0
                return
            }

            let notch = self.currentNotchMetrics()
            let earMargin: CGFloat = notch.hasNotch ? 24.0 : 12.0
            let pillLeft = self.panel.frame.minX + earMargin
            let pillRight = self.panel.frame.maxX - earMargin
            let pillH: CGFloat = notch.hasNotch ? max(28.0, notch.notchHeight) : 28.0
            let dy = screen.frame.maxY - loc.y

            let edgeX = max(0.0, max(pillLeft - loc.x, loc.x - pillRight))
            let edgeY = max(0.0, dy - pillH)

            // Outer wake box: perk ears when approaching from below or just beside the pill
            // (avoid waking when hovering unrelated menu bar icons far along the top bar)
            let sideWakeLimit: CGFloat = dy <= pillH ? 18.0 : 85.0
            let inWake = (edgeX <= sideWakeLimit && edgeY <= 95.0 && dy >= -4.0)
            self.pushProximityIfChanged(wake: inWake)

            // Inner pill box -> open after ~150ms dwell strictly inside visible pill (requires exit after collapse)
            let inInnerPill = (edgeX <= 0.0 && edgeY <= 1.0 && dy >= -2.0)
            if !inInnerPill {
                self.requireExitAfterCollapse = false
                self.insidePillTicks = 0
            } else if !self.requireExitAfterCollapse {
                self.insidePillTicks += 1
                if self.insidePillTicks >= 3 {
                    self.insidePillTicks = 0
                    DispatchQueue.main.async {
                        self.webView.evaluateJavaScript("window.BreakGuardianHost && window.BreakGuardianHost.openFromHost();", completionHandler: nil)
                    }
                }
            }
        }
    }

    private func pushProximityIfChanged(wake: Bool) {
        guard wake != lastWakeState else { return }
        lastWakeState = wake

        let js = String(format: "window.BreakGuardianHost && window.BreakGuardianHost.setProximity(%@);",
                        wake ? "true" : "false")
        DispatchQueue.main.async {
            self.webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    private func stopHoverWatch() {
        hoverWatchTimer?.invalidate()
        hoverWatchTimer = nil
        outsideHoverTicks = 0
    }

    @objc private func screensChanged() {
        let count = max(1, NSScreen.screens.count)
        if selectedScreenIndex >= count {
            selectedScreenIndex = 0
        }
        repositionPanel(animated: false)
        pushHostState(triggerLunch: false)
    }

    private func resetIdleTracking(clearCraftMode: Bool) {
        stillThereActive = false
        stillThereStartedAt = nil
        stillThereIdleAtPrompt = 0
        musicPausedForStillThere = false
        if clearCraftMode {
            craftModeForBlock = false
        }
        idleWatchResetAt = Date()
    }

    private func triggerAwayFreeze(idleSeconds: Int, reason: String) {
        guard !awayTriggeredForBlock else { return }
        awayTriggeredForBlock = true
        stillThereActive = false
        stillThereStartedAt = nil
        stillThereIdleAtPrompt = 0
        musicPausedForStillThere = false
        activePhase = "away"
        bridge.stopMusicAndRestoreVolumeForBreak(musicWasEnabled: true)
        logger.log(
            source: .auto,
            event: "AWAY_FREEZE",
            mode: "away",
            details: "idle=\(idleSeconds)s | reason=\(reason) | mic=off"
        )
        bridge.updateLiveStatus(
            phase: "away",
            intent: activeIntent,
            targetMinutes: activeTargetMinutes,
            drinksCount: bridge.currentWaterCount()
        )
        DispatchQueue.main.async { [weak self] in
            self?.webView.callAsyncJavaScript(
                "window.BreakGuardianHost && window.BreakGuardianHost.enterAwayRecovery(idle);",
                arguments: ["idle": idleSeconds],
                in: nil,
                in: .page,
                completionHandler: nil
            )
        }
    }

    private func triggerFreeAutoSleep(reason: String, idleOrSleptSeconds: Int, notifyWebView: Bool = true) {
        guard activePhase == "free" else { return }
        awayTriggeredForBlock = false
        lastReportedFreeIdle = 0
        resetIdleTracking(clearCraftMode: true)
        activePhase = "sleep"
        activeIntent = ""
        companion.hide()
        bridge.restoreVolumeOnly()
        logger.log(
            source: .auto,
            event: "FREE_AUTO_SLEEP",
            mode: "sleep",
            details: "reason=\(reason) | elapsed_idle=\(idleOrSleptSeconds)s"
        )
        bridge.updateLiveStatus(
            phase: "sleep",
            intent: "",
            targetMinutes: 0,
            drinksCount: bridge.currentWaterCount()
        )
        if notifyWebView {
            DispatchQueue.main.async { [weak self] in
                self?.webView.evaluateJavaScript(
                    "window.BreakGuardianHost && window.BreakGuardianHost.autoSleepFromFree(true);",
                    completionHandler: nil
                )
            }
        }
    }

    @objc private func systemWillSleep() {
        sleepStartedAt = Date()
        logger.log(source: .system, event: "SYSTEM_SLEEP", mode: activePhase, details: "mac_sleeping")
    }

    @objc private func systemDidWake() {
        guard let started = sleepStartedAt else { return }
        sleepStartedAt = nil
        let slept = Int(max(0, Date().timeIntervalSince(started)))
        logger.log(source: .system, event: "SYSTEM_WAKE", mode: activePhase, details: "slept=\(slept)s")
        if AppUpdater.shouldRunAutomaticCheck(
            lastAttemptAt: lastUpdateCheckAt,
            lastSucceeded: updater.lastCheckSucceeded,
            bootRetryPending: bootUpdateRetryPending,
            now: Date(),
            isWake: true
        ) {
            DispatchQueue.main.asyncAfter(deadline: .now() + 8.0) { [weak self] in
                self?.runSilentUpdateCheck(isBoot: false)
            }
        }
        guard slept > 0 else { return }
        if activePhase == "free", !craftModeForBlock {
            let effectiveIdle = Int(min(bridge.idleSeconds(), max(0, Date().timeIntervalSince(idleWatchResetAt))))
            if slept >= Self.freeAutoSleepIdleSeconds || effectiveIdle >= Self.freeAutoSleepIdleSeconds {
                triggerFreeAutoSleep(reason: "wake_60m", idleOrSleptSeconds: max(slept, effectiveIdle))
                return
            }
        }
        if slept > 15 && stillThereActive {
            resetIdleTracking(clearCraftMode: false)
        }
        DispatchQueue.main.async { [weak self] in
            if slept > 15 {
                self?.webView.callAsyncJavaScript(
                    "window.BreakGuardianHost && window.BreakGuardianHost.dismissStillThereCheckin();",
                    arguments: [:],
                    in: nil,
                    in: .page,
                    completionHandler: nil
                )
            }
            self?.webView.callAsyncJavaScript(
                "window.BreakGuardianHost && window.BreakGuardianHost.adjustForSystemSleep(slept);",
                arguments: ["slept": slept],
                in: nil,
                in: .page,
                completionHandler: nil
            )
        }
    }

    private func currentScreen() -> NSScreen? {
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return nil }
        return screens[selectedScreenIndex % screens.count]
    }

    private func currentNotchMetrics() -> (hasNotch: Bool, notchWidth: CGFloat, notchHeight: CGFloat, notchCenterOffsetX: CGFloat) {
        guard let screen = currentScreen() else {
            return (false, 0, 0, 0)
        }
        let topInset = screen.safeAreaInsets.top
        guard topInset > 0 else {
            return (false, 0, 0, 0)
        }
        let notchH = round(topInset)
        var notchW: CGFloat = 180.0
        var offsetX: CGFloat = 0.0
        if let leftArea = screen.auxiliaryTopLeftArea,
           let rightArea = screen.auxiliaryTopRightArea,
           rightArea.minX > leftArea.maxX {
            notchW = max(120.0, round(rightArea.minX - leftArea.maxX))
            let notchMidX = (leftArea.maxX + rightArea.minX) * 0.5
            offsetX = round(notchMidX - screen.frame.midX)
        }
        return (true, notchW, max(24.0, notchH), offsetX)
    }

    private func screenLabel() -> String {
        let screens = NSScreen.screens
        let isFr = config.language == "fr"
        guard !screens.isEmpty else { return isFr ? "Principal" : "Main" }
        let idx = selectedScreenIndex % screens.count
        if idx == 0 { return isFr ? "Principal" : "Main" }
        return isFr ? "Écran \(idx + 1)" : "Display \(idx + 1)"
    }

    private func repositionPanel(animated: Bool) {
        guard let screen = currentScreen() else { return }
        let w = currentWidth
        let h = currentHeight
        let notch = currentNotchMetrics()

        // Flush with very top of screen (wrapping hardware notch when present)
        let topAnchorY = screen.frame.maxY
        let targetCenterX = screen.frame.midX + notch.notchCenterOffsetX
        let anchorX: CGFloat
        if notch.hasNotch, let customAnchor = currentAnchorX, customAnchor > 0, customAnchor < w {
            anchorX = customAnchor
        } else {
            anchorX = w * 0.5
        }
        let originX = round(targetCenterX - anchorX)
        let originY = round(topAnchorY - h)
        let targetFrame = NSRect(x: originX, y: originY, width: w, height: h)

        if animated {
            NSAnimationContext.runAnimationGroup { ctx in
                ctx.duration = 0.14
                ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                panel.animator().setFrame(targetFrame, display: true)
            }
        } else {
            panel.setFrame(targetFrame, display: true)
        }
        panel.level = isModalPickerOpen ? .floating : Self.topOverlayLevel
        panel.orderFrontRegardless()
    }

    // MARK: - WKNavigationDelegate
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let allowed = navigationAction.targetFrame?.isMainFrame == true
            && LocalWebViewGuard.isAllowedNavigation(navigationAction.request.url)
        decisionHandler(allowed ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        if let restored = pendingRestoredSession {
            pendingRestoredSession = nil
            webView.callAsyncJavaScript(
                "window.BreakGuardianHost && window.BreakGuardianHost.restoreSession(session);",
                arguments: ["session": restored],
                in: nil,
                in: .page,
                completionHandler: nil
            )
            if (restored["companionOut"] as? Bool) == true {
                let rPhase = restored["phase"] as? String ?? "sleep"
                let rSpecies = rPhase == "free" ? "fox" : "bunny"
                let rMood: String
                if rPhase == "free" {
                    rMood = "chill"
                } else {
                    rMood = LocalWebViewGuard.allowedMoods.contains(rPhase) ? rPhase : "focus"
                }
                companion.show(onScreenIndex: selectedScreenIndex, species: rSpecies, mood: rMood, phase: rPhase, timerText: "…", language: config.language)
            }
        }
        pushHostState(triggerLunch: false)
        bridge.updateLiveStatus(
            phase: activePhase,
            intent: activeIntent,
            targetMinutes: activeTargetMinutes,
            drinksCount: bridge.currentWaterCount()
        )
        if expandOnNextLoad {
            expandOnNextLoad = false
            openCardFromHost()
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loadUI()
    }

    // MARK: - Periodic System Monitor (Mic + Water + Lunch + Media + Idle Auto-Freeze)
    private func startBackgroundMonitor() {
        statusTimer = Timer.scheduledTimer(withTimeInterval: 5.0, repeats: true) { [weak self] _ in
            guard let self = self else { return }
            let inMeeting = self.bridge.isMicrophoneInUse()
            if inMeeting != self.lastMicInUse {
                self.lastMicInUse = inMeeting
                self.logger.log(source: .system, event: "MIC_CHANGED", mode: self.activePhase, details: "in_use=\(inMeeting)")
            }
            let isFocusPhase = ["focus", "stretch", "overtime"].contains(self.activePhase)
            if self.activePhase == "free" {
                let rawIdle = self.bridge.idleSeconds()
                let sinceReset = Date().timeIntervalSince(self.idleWatchResetAt)
                let effectiveIdle = Int(min(rawIdle, max(0, sinceReset)))
                if !inMeeting && !self.craftModeForBlock && effectiveIdle >= Self.freeAutoSleepIdleSeconds {
                    self.triggerFreeAutoSleep(reason: "idle_60m", idleOrSleptSeconds: effectiveIdle)
                } else {
                    self.lastReportedFreeIdle = effectiveIdle
                }
            } else {
                self.lastReportedFreeIdle = 0
            }

            if isFocusPhase {
                if inMeeting && self.stillThereActive {
                    let shouldResume = self.musicPausedForStillThere
                    self.resetIdleTracking(clearCraftMode: false)
                    self.bridge.resumeMusicAfterChimeIfNeeded(shouldResume)
                    self.logger.log(source: .auto, event: "STILL_THERE_AUTO_MIC", mode: self.activePhase, details: "mic_active_cancelled_prompt")
                    DispatchQueue.main.async {
                        self.webView.callAsyncJavaScript(
                            "window.BreakGuardianHost && window.BreakGuardianHost.dismissStillThereCheckin();",
                            arguments: [:],
                            in: nil,
                            in: .page,
                            completionHandler: nil
                        )
                    }
                } else if self.stillThereActive, let started = self.stillThereStartedAt {
                    let elapsedSincePrompt = Date().timeIntervalSince(started)
                    if elapsedSincePrompt >= TimeInterval(self.config.stillThereCountdownSeconds + 2) {
                        let totalIdle = self.stillThereIdleAtPrompt + Int(elapsedSincePrompt)
                        self.triggerAwayFreeze(idleSeconds: totalIdle, reason: "still_there_timeout")
                        return
                    }
                } else if !inMeeting && !self.awayTriggeredForBlock && !self.craftModeForBlock {
                    let rawIdle = self.bridge.idleSeconds()
                    let sinceReset = Date().timeIntervalSince(self.idleWatchResetAt)
                    let effectiveIdle = min(rawIdle, max(0, sinceReset))
                    if effectiveIdle >= TimeInterval(self.config.idlePauseSeconds) {
                        self.stillThereActive = true
                        self.stillThereStartedAt = Date()
                        self.stillThereIdleAtPrompt = Int(effectiveIdle)
                        let countdown = self.config.stillThereCountdownSeconds
                        self.logger.log(
                            source: .auto,
                            event: "STILL_THERE_PROMPT",
                            mode: self.activePhase,
                            details: "idle=\(self.stillThereIdleAtPrompt)s | countdown=\(countdown)s"
                        )
                        self.bridge.playStillThereChime { [weak self] wasPlaying in
                            guard let self = self, self.stillThereActive else { return }
                            self.musicPausedForStillThere = wasPlaying
                            if wasPlaying {
                                self.pushHostState(triggerLunch: false)
                            }
                        }
                        DispatchQueue.main.async {
                            self.webView.callAsyncJavaScript(
                                "window.BreakGuardianHost && window.BreakGuardianHost.enterStillThereCheckin(idle, countdown);",
                                arguments: ["idle": self.stillThereIdleAtPrompt, "countdown": countdown],
                                in: nil,
                                in: .page,
                                completionHandler: nil
                            )
                        }
                    }
                }
            }

            if !self.isAutoUpdateCheckInFlight,
               self.lastUpdateCheckAt != nil,
               AppUpdater.shouldRunAutomaticCheck(
                lastAttemptAt: self.lastUpdateCheckAt,
                lastSucceeded: self.updater.lastCheckSucceeded,
                bootRetryPending: self.bootUpdateRetryPending,
                now: Date(),
                isWake: false
            ) {
                self.runSilentUpdateCheck(isBoot: false)
            }

            let lunch = self.bridge.checkLunchPrompt()
            let canTriggerLunch = lunch && !self.isExpanded
            let today = SystemBridge.todayString()
            if canTriggerLunch && self.activePhase == "sleep" && self.lunchPromptLoggedForDay != today {
                self.lunchPromptLoggedForDay = today
                self.logger.log(source: .auto, event: "LUNCH_PROMPT", mode: "lunch", details: "trigger_after=\(self.config.lunchPromptHour):\(String(format: "%02d", self.config.lunchPromptMinute))")
            }
            self.pushHostState(triggerLunch: canTriggerLunch)
        }
    }

    private func pushHostState(triggerLunch: Bool) {
        bridge.checkIsMediaPlaying { [weak self] playing in
            guard let self = self else { return }
            let installedApps = SystemBridge.detectInstalledMusicApps(
                including: (bundleId: self.config.musicAppBundleId, name: self.config.musicAppName)
            )
            let payload: [String: Any] = [
                "language": self.config.language,
                "waterCount": self.bridge.currentWaterCount(),
                "lastDrinkTimestampMs": self.bridge.lastDrinkTimestampMs(),
                "musicEnabled": self.bridge.isMusicPrefEnabled,
                "musicPlaying": playing,
                "musicAppBundleId": self.config.musicAppBundleId,
                "musicAppName": self.config.musicAppName,
                "hasMusicApp": !self.config.musicAppBundleId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                "installedMusicApps": installedApps,
                "dailyLogFormat": self.config.dailyLogFormat,
                "obsidianDailyDir": self.config.obsidianDailyDir,
                "eventLogPath": GuardianConfig.expand(self.config.eventLogFile).path,
                "needsSetup": self.setupPending,
                "preSignalMinutes": self.config.preSignalMinutes,
                "stillThereCountdownSeconds": self.config.stillThereCountdownSeconds,
                "freeIdleSeconds": self.activePhase == "free" ? self.lastReportedFreeIdle : 0,
                "freeSleepIdleSeconds": self.config.idlePauseSeconds,
                "craftModeForBlock": self.craftModeForBlock,
                "companionOut": self.companion.isVisible,
                "inMeeting": self.bridge.isMicrophoneInUse(),
                "screenCount": NSScreen.screens.count,
                "screenIndex": (self.selectedScreenIndex % max(1, NSScreen.screens.count)) + 1,
                "screenLabel": self.screenLabel(),
                "hasNotch": self.currentNotchMetrics().hasNotch,
                "notchWidth": self.currentNotchMetrics().notchWidth,
                "notchHeight": self.currentNotchMetrics().notchHeight,
                "updateStatus": self.updater.status.toPayload(),
                "lunchAvailable": self.bridge.isLunchAvailableNow(),
                "lunchDoneToday": self.bridge.isLunchDoneToday(),
                "triggerLunch": triggerLunch
            ]
            DispatchQueue.main.async {
                self.webView.callAsyncJavaScript(
                    "window.BreakGuardianHost && window.BreakGuardianHost.applyHostState(payload);",
                    arguments: ["payload": payload],
                    in: nil,
                    in: .page,
                    completionHandler: nil
                )
            }
        }
    }

    // MARK: - WKScriptMessageHandler
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }

        switch type {
        case "resize":
            let rawW = body["width"] as? CGFloat ?? 256
            let rawH = body["height"] as? CGFloat ?? 40
            guard rawW.isFinite, rawH.isFinite else { return }
            let w = min(800, max(100, rawW))
            let h = min(900, max(24, rawH))
            let rawAnchor = body["anchorX"] as? CGFloat
            let anchorX = (rawAnchor != nil && rawAnchor!.isFinite) ? min(w, max(0, rawAnchor!)) : nil
            let expanded = body["expanded"] as? Bool ?? false
            let sameAnchor = (currentAnchorX == nil && anchorX == nil)
                || (currentAnchorX != nil && anchorX != nil && abs(currentAnchorX! - anchorX!) < 0.5)
            let unchanged = abs(currentWidth - w) < 0.5 && abs(currentHeight - h) < 0.5 && isExpanded == expanded && sameAnchor
            if unchanged { return }
            let wasExpanded = isExpanded
            currentWidth = w
            currentHeight = h
            currentAnchorX = anchorX
            isExpanded = expanded
            panel.allowsKeyFocus = expanded
            if expanded {
                if !wasExpanded {
                    lastExpandedAt = Date()
                }
                lastWakeState = false
                requireExitAfterCollapse = false
                startHoverWatch()
            } else {
                stopHoverWatch()
                insidePillTicks = 0
                requireExitAfterCollapse = true
                panel.resignKey()
            }
            if !wasExpanded && expanded {
                expandRevealToken += 1
                let revealToken = expandRevealToken
                panel.alphaValue = 0.0
                repositionPanel(animated: false)
                let performReveal: () -> Void = { [weak self] in
                    guard let self = self,
                          self.isExpanded,
                          self.expandRevealToken == revealToken,
                          self.panel.alphaValue < 0.99 else { return }
                    NSAnimationContext.runAnimationGroup { ctx in
                        ctx.duration = 0.09
                        ctx.timingFunction = CAMediaTimingFunction(name: .easeOut)
                        self.panel.animator().alphaValue = 1.0
                    }
                }
                webView.callAsyncJavaScript(
                    "return await new Promise(r => requestAnimationFrame(() => requestAnimationFrame(() => r(true))));",
                    arguments: [:],
                    in: nil,
                    in: .page
                ) { _ in
                    DispatchQueue.main.async { performReveal() }
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.075) {
                    performReveal()
                }
            } else {
                if wasExpanded && !expanded {
                    expandRevealToken += 1
                    panel.alphaValue = 1.0
                }
                repositionPanel(animated: false)
            }

        case "drink":
            let updated = bridge.incrementWaterCount()
            logger.log(source: .user, event: "WATER_DRINK", mode: activePhase, details: "count=\(updated)")
            bridge.updateLiveStatus(
                phase: activePhase,
                intent: activeIntent,
                targetMinutes: activeTargetMinutes,
                drinksCount: updated
            )

        case "switchScreen":
            let count = NSScreen.screens.count
            guard count > 1 else { return }
            selectedScreenIndex = (selectedScreenIndex + 1) % count
            repositionPanel(animated: true)
            companion.moveToScreen(index: selectedScreenIndex)
            logger.log(source: .user, event: "SCREEN_SWITCH", mode: activePhase, details: "screen_index=\(selectedScreenIndex)")
            pushHostState(triggerLunch: false)

        case "saveSettings":
            let hadMusicBefore = !config.musicAppBundleId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
            let nextConfig = config.updatingUserSettings(
                language: body["language"] as? String ?? config.language,
                musicBundleId: body["musicAppBundleId"] as? String ?? "",
                musicName: body["musicAppName"] as? String ?? "",
                dailyLogFormat: body["dailyLogFormat"] as? String ?? "none",
                obsidianDailyDir: body["obsidianDailyDir"] as? String ?? ""
            )
            do {
                _ = try GuardianConfig.save(nextConfig)
                self.config = nextConfig
                self.bridge.updateConfig(nextConfig)
                let hasMusicNow = !nextConfig.musicAppBundleId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                if !hasMusicNow {
                    self.bridge.isMusicPrefEnabled = false
                } else if !hadMusicBefore {
                    self.bridge.isMusicPrefEnabled = true
                }
                self.setupPending = false
                let musicDesc = nextConfig.musicAppName.isEmpty ? "none" : nextConfig.musicAppName
                self.logger.log(
                    source: .user,
                    event: "CONFIG_SAVED",
                    mode: self.activePhase,
                    details: "music=\(musicDesc) | daily_log=\(nextConfig.dailyLogFormat)"
                )
                self.bridge.updateLiveStatus(
                    phase: self.activePhase,
                    intent: self.activeIntent,
                    targetMinutes: self.activeTargetMinutes,
                    drinksCount: self.bridge.currentWaterCount()
                )
                self.pushHostState(triggerLunch: false)
            } catch {
                fputs("⚠️ BreakGuardian: failed to save config: \(error)\n", stderr)
            }

        case "dismissSetup":
            let lang = body["language"] as? String ?? config.language
            let initialCfg = config.updatingUserSettings(
                language: lang,
                musicBundleId: config.musicAppBundleId,
                musicName: config.musicAppName,
                dailyLogFormat: config.dailyLogFormat,
                obsidianDailyDir: config.obsidianDailyDir
            )
            if !GuardianConfig.hasSavedConfig() {
                _ = try? GuardianConfig.save(initialCfg)
            }
            self.config = initialCfg
            self.bridge.updateConfig(initialCfg)
            self.setupPending = false
            self.logger.log(source: .user, event: "SETUP_SKIPPED", mode: self.activePhase, details: "wizard_skipped")
            self.pushHostState(triggerLunch: false)

        case "pickMusicApp":
            isModalPickerOpen = true
            panel.level = .floating
            NSApp.activate(ignoringOtherApps: true)
            let openPanel = NSOpenPanel()
            openPanel.canChooseFiles = true
            openPanel.canChooseDirectories = false
            openPanel.allowsMultipleSelection = false
            openPanel.allowedContentTypes = [.applicationBundle]
            openPanel.directoryURL = URL(fileURLWithPath: "/Applications")
            let response = openPanel.runModal()
            isModalPickerOpen = false
            panel.level = Self.topOverlayLevel
            panel.makeKeyAndOrderFront(nil)
            if response == .OK, let appURL = openPanel.url,
               let bundleId = Bundle(url: appURL)?.bundleIdentifier,
               GuardianConfig.isValidBundleId(bundleId) {
                let rawName = FileManager.default.displayName(atPath: appURL.path)
                let cleanName = rawName.hasSuffix(".app") ? String(rawName.dropLast(4)) : rawName
                webView.callAsyncJavaScript(
                    "window.BreakGuardianHost && window.BreakGuardianHost.applyPickedMusicApp(bundleId, name);",
                    arguments: ["bundleId": bundleId, "name": cleanName],
                    in: nil,
                    in: .page,
                    completionHandler: nil
                )
            }

        case "pickLogsDir":
            isModalPickerOpen = true
            panel.level = .floating
            NSApp.activate(ignoringOtherApps: true)
            let openPanel = NSOpenPanel()
            openPanel.canChooseFiles = false
            openPanel.canChooseDirectories = true
            openPanel.canCreateDirectories = true
            openPanel.allowsMultipleSelection = false
            if !config.obsidianDailyDir.isEmpty {
                openPanel.directoryURL = GuardianConfig.expand(config.obsidianDailyDir)
            } else {
                openPanel.directoryURL = FileManager.default.homeDirectoryForCurrentUser
            }
            let response = openPanel.runModal()
            isModalPickerOpen = false
            panel.level = Self.topOverlayLevel
            panel.makeKeyAndOrderFront(nil)
            if response == .OK, let dirURL = openPanel.url, GuardianConfig.isSafeDestination(dirURL) {
                webView.callAsyncJavaScript(
                    "window.BreakGuardianHost && window.BreakGuardianHost.applyPickedLogsDir(dirPath);",
                    arguments: ["dirPath": dirURL.path],
                    in: nil,
                    in: .page,
                    completionHandler: nil
                )
            }

        case "openEventLog":
            let logURL = GuardianConfig.expand(config.eventLogFile)
            guard GuardianConfig.isSafeDestination(logURL, allowedExtensions: ["log", "txt"]),
                  !GuardianConfig.isSymlink(at: logURL) else { break }
            if !FileManager.default.fileExists(atPath: logURL.path) {
                logger.log(source: .system, event: "OPEN_LOGS", mode: activePhase, details: "created_on_view")
            }
            logger.flushSync()
            if !NSWorkspace.shared.open(logURL) {
                NSWorkspace.shared.activateFileViewerSelecting([logURL])
            }

        case "checkUpdates":
            updater.checkForUpdates(silent: false) { [weak self] status in
                guard let self = self else { return }
                self.logger.log(source: .user, event: "CHECK_UPDATES", mode: self.activePhase, details: "state=\(status.state) | latest=\(status.latestVersion)")
                self.pushHostState(triggerLunch: false)
            }

        case "installUpdate":
            logger.log(source: .user, event: "INSTALL_UPDATE", mode: activePhase, details: "target=\(updater.status.latestVersion)")
            updater.installAvailableUpdate { [weak self] _ in
                self?.pushHostState(triggerLunch: false)
            }

        case "quitApp":
            logger.log(source: .user, event: "QUIT", mode: activePhase, details: "from_settings")
            logger.flushSync()
            NSApp.terminate(nil)

        case "setMusicPref":
            if let enabled = body["enabled"] as? Bool {
                bridge.isMusicPrefEnabled = enabled
            }

        case "copyAiSetupPrompt":
            let eventPath = GuardianConfig.expand(config.eventLogFile).path
            let waterPath = config.waterFileURL.path
            let cfgPath = GuardianConfig.configSaveURL().path
            let isFr = config.language == "fr"
            let promptText = isFr ? """
            Connecte Break Guardian à mon outil de notes / workflow :
            - Journal d'événements : \(eventPath)
            - Compteur d'eau : \(waterPath)
            - Config active : \(cfgPath)
            Vérifie mon dossier Obsidian ou Markdown et configure `daily_log_format` + `obsidian_daily_dir` (et `obsidian_live_file` si besoin) dans config.json.
            """ : """
            Connect Break Guardian to my notes / workflow:
            - Event timeline log: \(eventPath)
            - Water state JSON: \(waterPath)
            - Active config JSON: \(cfgPath)
            Inspect my Obsidian or Markdown folder and configure `daily_log_format` + `obsidian_daily_dir` (and optional `obsidian_live_file`) in config.json.
            """
            let pb = NSPasteboard.general
            pb.clearContents()
            pb.setString(promptText, forType: .string)
            logger.log(source: .user, event: "COPY_AI_PROMPT", mode: activePhase, details: "copied_to_clipboard")

        case "openMusicApp":
            bridge.openMusicApp(activate: true)

        case "startFree":
            let intent = String((body["intent"] as? String ?? "").prefix(240))
            let music = body["musicEnabled"] as? Bool ?? false
            let craftMode = body["craftMode"] as? Bool ?? false
            activeTargetMinutes = 0
            activeIntent = intent
            activePhase = "free"
            awayTriggeredForBlock = false
            lastReportedFreeIdle = 0
            resetIdleTracking(clearCraftMode: true)
            craftModeForBlock = craftMode
            let intentDesc = intent.trimmingCharacters(in: .whitespacesAndNewlines)
            logger.log(
                source: .user,
                event: "START_FREE",
                mode: "free",
                details: "mode=fox_companion | music=\(music ? "on" : "off") | craft=\(craftMode ? "on" : "off")" + (intentDesc.isEmpty ? "" : " | intent=\"\(intentDesc)\"")
            )
            bridge.startMusicIfEnabled(music) { [weak self] appName in
                DispatchQueue.main.async {
                    self?.webView.callAsyncJavaScript(
                        "window.BreakGuardianHost && window.BreakGuardianHost.showMusicWarmupHint(appName);",
                        arguments: ["appName": appName],
                        in: nil,
                        in: .page,
                        completionHandler: nil
                    )
                }
            }
            bridge.updateLiveStatus(
                phase: "free",
                intent: intent,
                targetMinutes: 0,
                drinksCount: bridge.currentWaterCount()
            )

        case "startBlock":
            let mins = min(1440, max(1, body["minutes"] as? Int ?? 50))
            let intent = String((body["intent"] as? String ?? "").prefix(240))
            let music = body["musicEnabled"] as? Bool ?? false
            let craftMode = body["craftMode"] as? Bool ?? false
            activeTargetMinutes = mins
            activeIntent = intent
            activePhase = "focus"
            awayTriggeredForBlock = false
            resetIdleTracking(clearCraftMode: true)
            craftModeForBlock = craftMode
            let intentDesc = intent.trimmingCharacters(in: .whitespacesAndNewlines)
            logger.log(
                source: .user,
                event: "START_FOCUS",
                mode: "focus",
                details: "target=\(mins)m | music=\(music ? "on" : "off") | craft=\(craftMode ? "on" : "off")" + (intentDesc.isEmpty ? "" : " | intent=\"\(intentDesc)\"")
            )
            bridge.startMusicIfEnabled(music) { [weak self] appName in
                DispatchQueue.main.async {
                    self?.webView.callAsyncJavaScript(
                        "window.BreakGuardianHost && window.BreakGuardianHost.showMusicWarmupHint(appName);",
                        arguments: ["appName": appName],
                        in: nil,
                        in: .page,
                        completionHandler: nil
                    )
                }
            }
            bridge.updateLiveStatus(
                phase: "focus",
                intent: intent,
                targetMinutes: mins,
                drinksCount: bridge.currentWaterCount()
            )

        case "resumeAfterAway":
            let rawPhase = body["phase"] as? String ?? "focus"
            let phase = LocalWebViewGuard.allowedFocusPhases.contains(rawPhase) ? rawPhase : "focus"
            let intent = String((body["intent"] as? String ?? activeIntent).prefix(240))
            let mins = min(1440, max(1, body["minutes"] as? Int ?? activeTargetMinutes))
            let craftMode = body["craftMode"] as? Bool ?? false
            activePhase = phase
            activeIntent = intent
            activeTargetMinutes = mins
            awayTriggeredForBlock = false
            resetIdleTracking(clearCraftMode: !craftMode)
            if craftMode {
                craftModeForBlock = true
            }
            logger.log(
                source: .user,
                event: "AWAY_RESUME",
                mode: phase,
                details: craftMode ? "target=\(mins)m | craft=on | keep_elapsed=true" : "target=\(mins)m"
            )
            bridge.updateLiveStatus(
                phase: phase,
                intent: intent,
                targetMinutes: mins,
                drinksCount: bridge.currentWaterCount()
            )
            if craftMode {
                pushHostState(triggerLunch: false)
            }

        case "toggleMusic":
            let playing = body["playing"] as? Bool ?? false
            logger.log(source: .user, event: "MUSIC_TOGGLE", mode: activePhase, details: "playing=\(playing)")
            bridge.toggleMusicPlayPause(wantPlaying: playing) { [weak self] appName in
                DispatchQueue.main.async {
                    self?.webView.callAsyncJavaScript(
                        "window.BreakGuardianHost && window.BreakGuardianHost.showMusicWarmupHint(appName);",
                        arguments: ["appName": appName],
                        in: nil,
                        in: .page,
                        completionHandler: nil
                    )
                }
            }

        case "enterStretch":
            activePhase = "stretch"
            logger.log(source: .auto, event: "STRETCH_SIGNAL", mode: "stretch", details: "remaining<=\(config.preSignalMinutes)m | fade_to=0")
            bridge.startStretchFadeOut(remainingSeconds: config.preSignalMinutes * 60)
            bridge.updateLiveStatus(
                phase: "stretch",
                intent: activeIntent,
                targetMinutes: activeTargetMinutes,
                drinksCount: bridge.currentWaterCount()
            )

        case "enterLanding":
            activePhase = "overtime"
            logger.log(source: .auto, event: "LANDING_REACHED", mode: "overtime", details: "target_elapsed=\(activeTargetMinutes)m")
            bridge.completeLandingFadeOut()
            bridge.updateLiveStatus(
                phase: "overtime",
                intent: activeIntent,
                targetMinutes: activeTargetMinutes,
                drinksCount: bridge.currentWaterCount()
            )

        case "stillThereContinue":
            let remaining = max(0, body["remaining"] as? Int ?? 0)
            let shouldResume = musicPausedForStillThere
            resetIdleTracking(clearCraftMode: false)
            bridge.resumeMusicAfterChimeIfNeeded(shouldResume)
            logger.log(source: .user, event: "STILL_THERE_OK", mode: activePhase, details: "action=continue | countdown_left=\(remaining)s")
            pushHostState(triggerLunch: false)

        case "stillThereCraftMode":
            let shouldResume = musicPausedForStillThere
            resetIdleTracking(clearCraftMode: false)
            craftModeForBlock = true
            bridge.resumeMusicAfterChimeIfNeeded(shouldResume)
            logger.log(source: .user, event: "CRAFT_MODE_ON", mode: activePhase, details: "idle_check=off_for_block")
            pushHostState(triggerLunch: false)

        case "stillTherePauseNow", "stillThereExpired":
            let extra = stillThereStartedAt.map { Int(max(0, Date().timeIntervalSince($0))) } ?? 0
            let totalIdle = max(config.idlePauseSeconds, stillThereIdleAtPrompt + extra)
            triggerAwayFreeze(
                idleSeconds: totalIdle,
                reason: type == "stillThereExpired" ? "still_there_expired" : "user_paused"
            )

        case "stopForBreak":
            let musicWasEnabled = body["musicWasEnabled"] as? Bool ?? false
            bridge.stopMusicAndRestoreVolumeForBreak(musicWasEnabled: musicWasEnabled)

        case "restoreVolumeOnly":
            bridge.restoreVolumeOnly()

        case "freeAutoSleep":
            let reason = String((body["reason"] as? String ?? "idle_60m").prefix(48))
            let idleSec = max(Self.freeAutoSleepIdleSeconds, (body["idleSeconds"] as? NSNumber)?.intValue ?? Self.freeAutoSleepIdleSeconds)
            triggerFreeAutoSleep(reason: reason, idleOrSleptSeconds: idleSec, notifyWebView: false)

        case "cancelBlock":
            activePhase = "sleep"
            activeIntent = ""
            awayTriggeredForBlock = false
            resetIdleTracking(clearCraftMode: true)
            logger.log(source: .user, event: "CANCEL_BLOCK", mode: "sleep", details: "returned_to_sleep")
            bridge.restoreVolumeOnly()
            bridge.updateLiveStatus(
                phase: "sleep",
                intent: "",
                targetMinutes: 0,
                drinksCount: bridge.currentWaterCount()
            )

        case "completeInterstitial":
            awayTriggeredForBlock = false
            resetIdleTracking(clearCraftMode: true)
            let save = body["save"] as? Bool ?? false
            let mins = min(1440, max(0, body["minutes"] as? Int ?? activeTargetMinutes))
            let note = String((body["note"] as? String ?? "").prefix(400))
            if save {
                let clean = note.trimmingCharacters(in: .whitespacesAndNewlines)
                logger.log(
                    source: .user,
                    event: "SESSION_LOGGED",
                    mode: "interstit",
                    details: "duration=\(mins)m | format=\(config.dailyLogFormat)" + (clean.isEmpty ? "" : " | note=\"\(clean)\"")
                )
                bridge.appendDailySessionLog(minutes: mins, note: note)
            }

        case "startPause":
            awayTriggeredForBlock = false
            resetIdleTracking(clearCraftMode: true)
            let pIntent = String((body["intent"] as? String ?? "").prefix(240))
            activePhase = "pause"
            activeIntent = pIntent
            let cleanIntent = pIntent.trimmingCharacters(in: .whitespacesAndNewlines)
            logger.log(
                source: .user,
                event: "START_PAUSE",
                mode: "pause",
                details: cleanIntent.isEmpty ? "free_timer" : "intent=\"\(cleanIntent)\""
            )
            bridge.updateLiveStatus(
                phase: activePhase,
                intent: pIntent,
                targetMinutes: 0,
                drinksCount: bridge.currentWaterCount()
            )

        case "endPause":
            let mins = min(1440, max(0, body["minutes"] as? Int ?? 0))
            let nextTarget = (body["next"] as? String) == "sleep" ? "sleep" : "idle"
            awayTriggeredForBlock = false
            resetIdleTracking(clearCraftMode: true)
            activePhase = "sleep"
            activeIntent = ""
            logger.log(source: .user, event: "END_PAUSE", mode: "sleep", details: "duration=\(mins)m | next=\(nextTarget)")
            if nextTarget == "idle" {
                bridge.updateLiveStatus(
                    phase: "sleep",
                    intent: "",
                    targetMinutes: 0,
                    drinksCount: bridge.currentWaterCount()
                )
            }

        case "pauseMilestone3m":
            logger.log(source: .auto, event: "PAUSE_3M_CHIME", mode: "pause", details: "mic_in_use=\(bridge.isMicrophoneInUse())")
            bridge.playGentlePauseChime()

        case "prepareNextBlock":
            awayTriggeredForBlock = false
            resetIdleTracking(clearCraftMode: true)
            activePhase = "sleep"
            activeIntent = ""
            bridge.restoreVolumeOnly()
            logger.log(source: .user, event: "CHAIN_NEXT_BLOCK", mode: "sleep", details: "ready_without_break")
            bridge.updateLiveStatus(
                phase: "sleep",
                intent: "",
                targetMinutes: 0,
                drinksCount: bridge.currentWaterCount()
            )

        case "goToSleep":
            awayTriggeredForBlock = false
            resetIdleTracking(clearCraftMode: true)
            activePhase = "sleep"
            activeIntent = ""
            logger.log(source: .user, event: "GO_TO_SLEEP", mode: "sleep", details: "idle_ready")
            bridge.updateLiveStatus(
                phase: "sleep",
                intent: "",
                targetMinutes: 0,
                drinksCount: bridge.currentWaterCount()
            )

        case "lunchDone":
            awayTriggeredForBlock = false
            resetIdleTracking(clearCraftMode: true)
            logger.log(source: .user, event: "LUNCH_BREAK", mode: "lunch", details: "lunch_started")
            bridge.markLunchDone()

        case "lunchSnooze":
            logger.log(source: .user, event: "LUNCH_SNOOZE", mode: "sleep", details: "snoozed=30m")
            bridge.snoozeLunch(minutes: 30)

        case "lunchDismiss":
            awayTriggeredForBlock = false
            resetIdleTracking(clearCraftMode: true)
            logger.log(source: .user, event: "LUNCH_DISMISSED", mode: "sleep", details: "skipped_today")
            bridge.markLunchDone()
            pushHostState(triggerLunch: false)

        case "toggleCompanion":
            let out = body["out"] as? Bool ?? false
            let species = LocalWebViewGuard.sanitizedSpecies(body["species"])
            let fallbackMood = species == "fox" ? "chill" : "focus"
            let rawMood = body["mood"] as? String ?? fallbackMood
            let mood = LocalWebViewGuard.allowedMoods.contains(rawMood) ? rawMood : fallbackMood
            let phase = LocalWebViewGuard.sanitizedCompanionPhase(body["phase"], fallback: activePhase)
            let timerText = String((body["timer"] as? String ?? "Zzz").prefix(32))
            let drinkSeq = max(0, (body["drinkSeq"] as? NSNumber)?.intValue ?? 0)
            logger.log(source: .user, event: out ? "COMPANION_OUT" : "COMPANION_IN", mode: activePhase, details: "species=\(species) | mood=\(mood)")
            if out {
                companion.show(onScreenIndex: selectedScreenIndex, species: species, mood: mood, phase: phase, timerText: timerText, language: config.language, drinkSeq: drinkSeq)
            } else {
                companion.hide()
            }

        case "saveSessionState":
            guard let raw = body["state"] as? [String: Any] else { return }
            let allowedPhases: Set<String> = ["sleep", "focus", "free", "stretch", "overtime", "pause", "interstitial", "away", "lunch"]
            let rawPhase = raw["phase"] as? String ?? "sleep"
            let phase = allowedPhases.contains(rawPhase) ? rawPhase : "sleep"
            func finiteTimestamp(_ raw: Any?) -> Double {
                guard let v = (raw as? NSNumber)?.doubleValue, v.isFinite, v >= 0 else { return 0 }
                return v
            }
            var sanitized: [String: Any] = [
                "phase": phase,
                "intent": String((raw["intent"] as? String ?? "").prefix(240)),
                "interstitialNote": String((raw["interstitialNote"] as? String ?? "").prefix(400)),
                "interstitialPauseIntent": String((raw["interstitialPauseIntent"] as? String ?? "").prefix(240)),
                "awayNote": String((raw["awayNote"] as? String ?? "").prefix(400)),
                "blockStartMs": finiteTimestamp(raw["blockStartMs"]),
                "targetSeconds": min(86400, max(0, (raw["targetSeconds"] as? NSNumber)?.intValue ?? 3000)),
                "craftModeForBlock": raw["craftModeForBlock"] as? Bool ?? false,
                "musicEnabled": raw["musicEnabled"] as? Bool ?? false,
                "stretchSignaled": raw["stretchSignaled"] as? Bool ?? false,
                "landingSignaled": raw["landingSignaled"] as? Bool ?? false,
                "completedMinutes": min(1440, max(0, (raw["completedMinutes"] as? NSNumber)?.intValue ?? 0)),
                "completedSeconds": min(86400, max(0, (raw["completedSeconds"] as? NSNumber)?.intValue ?? 0)),
                "completedFromFree": raw["completedFromFree"] as? Bool ?? false,
                "pendingLunchFromFocus": raw["pendingLunchFromFocus"] as? Bool ?? false,
                "focusSecondsSinceBreak": min(86400, max(0, (raw["focusSecondsSinceBreak"] as? NSNumber)?.intValue ?? 0)),
                "sleepEnteredAtMs": finiteTimestamp(raw["sleepEnteredAtMs"]),
                "pauseStartMs": finiteTimestamp(raw["pauseStartMs"]),
                "pauseIntent": String((raw["pauseIntent"] as? String ?? "").prefix(240)),
                "pauseMilestoneNotified": raw["pauseMilestoneNotified"] as? Bool ?? false,
                "awayWorkedMinutes": min(1440, max(0, (raw["awayWorkedMinutes"] as? NSNumber)?.intValue ?? 0)),
                "awayDurationMinutes": min(1440, max(0, (raw["awayDurationMinutes"] as? NSNumber)?.intValue ?? 5)),
                "awayFrozenElapsed": min(86400, max(0, (raw["awayFrozenElapsed"] as? NSNumber)?.intValue ?? 0)),
                "companionOut": raw["companionOut"] as? Bool ?? false,
                "freeActiveStreakSeconds": min(86400, max(0, (raw["freeActiveStreakSeconds"] as? NSNumber)?.intValue ?? 0)),
                "foxSinceWaterSeconds": min(86400, max(0, (raw["foxSinceWaterSeconds"] as? NSNumber)?.intValue ?? 0)),
                "foxWaterPromptActive": raw["foxWaterPromptActive"] as? Bool ?? false,
                "foxWaterPromptSeconds": min(3600, max(0, (raw["foxWaterPromptSeconds"] as? NSNumber)?.intValue ?? 0)),
                "lunchDoneToday": raw["lunchDoneToday"] as? Bool ?? false
            ]
            if let beforeFree = raw["companionOutBeforeFree"] as? Bool {
                sanitized["companionOutBeforeFree"] = beforeFree
            }
            bridge.saveSessionState(sanitized)

        case "companionSync":
            let species = LocalWebViewGuard.sanitizedSpecies(body["species"])
            let fallbackMood = species == "fox" ? "chill" : "focus"
            let rawMood = body["mood"] as? String ?? fallbackMood
            let mood = LocalWebViewGuard.allowedMoods.contains(rawMood) ? rawMood : fallbackMood
            let phase = LocalWebViewGuard.sanitizedCompanionPhase(body["phase"], fallback: activePhase)
            let timerText = String((body["timer"] as? String ?? "Zzz").prefix(32))
            let drinkSeq = max(0, (body["drinkSeq"] as? NSNumber)?.intValue ?? 0)
            companion.sync(species: species, mood: mood, phase: phase, timerText: timerText, language: config.language, drinkSeq: drinkSeq)

        default:
            break
        }
    }
}
