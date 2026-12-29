import AppKit
import WebKit

/// Breaks the strong WKUserContentController -> messageHandler retain cycle.
final class WeakScriptMessageHandler: NSObject, WKScriptMessageHandler {
    weak var target: WKScriptMessageHandler?

    init(_ target: WKScriptMessageHandler) {
        self.target = target
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        target?.userContentController(userContentController, didReceive: message)
    }
}

final class CompanionWindowController: NSObject, WKScriptMessageHandler, WKNavigationDelegate {
    private let panel: IslandPanel
    private let webView: IslandWebView
    private var currentScreenIndex: Int = 0
    private var proximityTimer: Timer?
    private var lastNearState: Bool = false
    private var lastHoverState: Bool = false
    private var isLoaded: Bool = false
    private var showRevealToken: Int = 0
    private var pendingSync: (species: String, mood: String, phase: String, timerText: String, language: String, drinkSeq: Int)?
    private var lastSyncedKey: String?
    private var dragOffset: NSPoint?
    private(set) var hasCustomPosition: Bool = false
    var onDockRequested: (() -> Void)?
    var onFoxDrinkRequested: (() -> Void)?
    var onFoxDrinkDone: ((Int) -> Void)?

    private(set) var isVisible: Bool = false
    var panelWindow: NSWindow { panel }

    override init() {
        let initialRect = NSRect(x: 0, y: 0, width: 144, height: 132)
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

        contentController.add(WeakScriptMessageHandler(self), name: "companion")
        webView.navigationDelegate = self
        LocalWebViewGuard.configureTransparentBackground(webView)
        webView.autoresizingMask = [.width, .height]

        panel.allowsKeyFocus = false
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        panel.acceptsMouseMovedEvents = true
        panel.isMovableByWindowBackground = false
        panel.contentView = webView

        loadUI()

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(screensChanged),
            name: NSApplication.didChangeScreenParametersNotification,
            object: nil
        )
    }

    private func loadUI() {
        isLoaded = false
        if let uiDir = LocalWebViewGuard.uiDirectoryURL() {
            let url = uiDir.appendingPathComponent("companion.html")
            webView.loadFileURL(url, allowingReadAccessTo: uiDir)
        }
    }

    func show(onScreenIndex index: Int, species: String = "bunny", mood: String, phase: String = "sleep", timerText: String, language: String = "en", drinkSeq: Int = 0) {
        let wasVisible = isVisible
        currentScreenIndex = index
        let frameOffScreen = !NSScreen.screens.contains { $0.visibleFrame.intersects(panel.frame) }
        if !isVisible || frameOffScreen {
            hasCustomPosition = false
        }
        positionAtCornerIfNeeded(force: !isVisible || frameOffScreen)
        isVisible = true
        showRevealToken += 1
        let token = showRevealToken
        let reveal: () -> Void = { [weak self] in
            guard let self = self, self.isVisible, self.showRevealToken == token else { return }
            self.panel.orderFrontRegardless()
        }
        sync(species: species, mood: mood, phase: phase, timerText: timerText, language: language, drinkSeq: drinkSeq) {
            DispatchQueue.main.async { reveal() }
        }
        if wasVisible || !isLoaded {
            reveal()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { reveal() }
        }
        startProximityWatch()
    }

    func hide() {
        isVisible = false
        showRevealToken += 1
        pendingSync = nil
        lastSyncedKey = nil
        dragOffset = nil
        hasCustomPosition = false
        stopProximityWatch()
        DispatchQueue.main.async { [weak self] in
            self?.webView.evaluateJavaScript("window.CompanionHost && window.CompanionHost.resetLocalActions && window.CompanionHost.resetLocalActions();", completionHandler: nil)
        }
        panel.orderOut(nil)
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
        proximityTimer?.invalidate()
        webView.configuration.userContentController.removeScriptMessageHandler(forName: "companion")
    }

    @objc private func screensChanged() {
        guard isVisible else { return }
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }
        if !screens.contains(where: { $0.visibleFrame.intersects(panel.frame) }) {
            currentScreenIndex = min(currentScreenIndex, screens.count - 1)
            positionAtCornerIfNeeded(force: true)
        }
    }

    private func pushProximity(force: Bool = false) {
        let loc = NSEvent.mouseLocation
        let frame = panel.frame
        let near = frame.insetBy(dx: -100, dy: -100).contains(loc)
        let hovering = frame.contains(loc)
        if force {
            lastNearState = near
            lastHoverState = hovering
            let js = "window.CompanionHost && window.CompanionHost.setProximity(\(near ? "true" : "false"), \(hovering ? "true" : "false"));"
            DispatchQueue.main.async { [weak self] in
                self?.webView.evaluateJavaScript(js, completionHandler: nil)
            }
        } else {
            pushProximityIfChanged(near: near, hovering: hovering)
        }
    }

    private func startProximityWatch() {
        proximityTimer?.invalidate()
        lastNearState = false
        lastHoverState = false
        pushProximity(force: true)
        let timer = Timer(timeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self = self, self.isVisible else { return }
            self.pushProximity(force: false)
        }
        RunLoop.main.add(timer, forMode: .common)
        proximityTimer = timer
    }

    private func stopProximityWatch() {
        proximityTimer?.invalidate()
        proximityTimer = nil
        lastNearState = false
        lastHoverState = false
    }

    private func pushProximityIfChanged(near: Bool, hovering: Bool) {
        guard near != lastNearState || hovering != lastHoverState else { return }
        lastNearState = near
        lastHoverState = hovering
        let js = "window.CompanionHost && window.CompanionHost.setProximity(\(near ? "true" : "false"), \(hovering ? "true" : "false"));"
        DispatchQueue.main.async { [weak self] in
            self?.webView.evaluateJavaScript(js, completionHandler: nil)
        }
    }

    func moveToScreen(index: Int) {
        if hasCustomPosition { return }
        currentScreenIndex = index
        if isVisible {
            positionAtCornerIfNeeded(force: true)
        }
    }

    private func clampOrigin(_ candidate: NSPoint, aroundCursor cursor: NSPoint) -> NSPoint {
        let screens = NSScreen.screens
        let size = panel.frame.size
        var next = candidate
        if let idx = screens.firstIndex(where: { $0.frame.contains(cursor) }) {
            currentScreenIndex = idx
            let vf = screens[idx].visibleFrame
            next.x = min(max(next.x, vf.minX), max(vf.minX, vf.maxX - size.width))
            next.y = min(max(next.y, vf.minY), max(vf.minY, vf.maxY - size.height))
        } else if let fallback = screens.first(where: { $0.visibleFrame.intersects(panel.frame) }) ?? NSScreen.main {
            let vf = fallback.visibleFrame
            next.x = min(max(next.x, vf.minX), max(vf.minX, vf.maxX - size.width))
            next.y = min(max(next.y, vf.minY), max(vf.minY, vf.maxY - size.height))
        }
        return next
    }

    func sync(species: String = "bunny", mood: String, phase: String = "sleep", timerText: String, language: String = "en", drinkSeq: Int = 0, completion: (() -> Void)? = nil) {
        guard isVisible else {
            completion?()
            return
        }
        pendingSync = (species, mood, phase, timerText, language, drinkSeq)
        guard isLoaded else {
            completion?()
            return
        }
        let syncKey = "\(species)|\(mood)|\(phase)|\(timerText)|\(language)|\(drinkSeq)"
        if completion == nil && syncKey == lastSyncedKey {
            return
        }
        lastSyncedKey = syncKey
        let payload: [String: Any] = [
            "species": species,
            "mood": mood,
            "phase": phase,
            "timer": timerText,
            "language": language,
            "drinkSeq": drinkSeq
        ]
        let script = completion != nil
            ? "window.CompanionHost && window.CompanionHost.sync(payload); return await new Promise(r => requestAnimationFrame(() => r(true)));"
            : "window.CompanionHost && window.CompanionHost.sync(payload); return true;"
        DispatchQueue.main.async { [weak self] in
            self?.webView.callAsyncJavaScript(
                script,
                arguments: ["payload": payload],
                in: nil,
                in: .page
            ) { result in
                if case .failure = result {
                    self?.lastSyncedKey = nil
                }
                completion?()
            }
        }
    }

    private func positionAtCornerIfNeeded(force: Bool) {
        guard force else { return }
        let screens = NSScreen.screens
        guard !screens.isEmpty else { return }
        let screen = screens[currentScreenIndex % screens.count]
        let vf = screen.visibleFrame
        let originX = round(vf.maxX - 156)
        let originY = round(vf.minY + 18)
        panel.setFrameOrigin(NSPoint(x: originX, y: originY))
    }

    // MARK: - WKNavigationDelegate
    func webView(_ webView: WKWebView, decidePolicyFor navigationAction: WKNavigationAction, decisionHandler: @escaping (WKNavigationActionPolicy) -> Void) {
        let allowed = navigationAction.targetFrame?.isMainFrame == true
            && LocalWebViewGuard.isAllowedNavigation(navigationAction.request.url)
        decisionHandler(allowed ? .allow : .cancel)
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        isLoaded = true
        lastSyncedKey = nil
        if let pending = pendingSync, isVisible {
            sync(species: pending.species, mood: pending.mood, phase: pending.phase, timerText: pending.timerText, language: pending.language, drinkSeq: pending.drinkSeq)
        }
    }

    func webViewWebContentProcessDidTerminate(_ webView: WKWebView) {
        loadUI()
    }

    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        guard let body = message.body as? [String: Any],
              let type = body["type"] as? String else { return }
        switch type {
        case "dockBack":
            DispatchQueue.main.async { [weak self] in
                self?.onDockRequested?()
            }
        case "foxDrink":
            DispatchQueue.main.async { [weak self] in
                self?.onFoxDrinkRequested?()
            }
        case "foxDrinkDone":
            let seq = (body["drinkSeq"] as? NSNumber)?.intValue ?? 0
            DispatchQueue.main.async { [weak self] in
                self?.onFoxDrinkDone?(seq)
            }
        case "dragStart":
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                let mouse = NSEvent.mouseLocation
                let origin = self.panel.frame.origin
                self.dragOffset = NSPoint(x: mouse.x - origin.x, y: mouse.y - origin.y)
            }
        case "dragMove":
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                let mouse = NSEvent.mouseLocation
                let size = self.panel.frame.size
                let offset = self.dragOffset ?? NSPoint(x: size.width * 0.5, y: size.height * 0.5)
                let candidate = NSPoint(x: mouse.x - offset.x, y: mouse.y - offset.y)
                self.hasCustomPosition = true
                self.panel.setFrameOrigin(self.clampOrigin(candidate, aroundCursor: mouse))
            }
        case "dragEnd":
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.dragOffset = nil
                self.pushProximity(force: true)
            }
        case "dragBy":
            guard let dx = (body["dx"] as? NSNumber)?.doubleValue,
                  let dy = (body["dy"] as? NSNumber)?.doubleValue,
                  dx.isFinite, dy.isFinite else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                let mouse = NSEvent.mouseLocation
                let candidate = NSPoint(x: self.panel.frame.origin.x + dx, y: self.panel.frame.origin.y - dy)
                self.hasCustomPosition = true
                self.panel.setFrameOrigin(self.clampOrigin(candidate, aroundCursor: mouse))
            }
        case "resetCorner":
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                self.dragOffset = nil
                self.hasCustomPosition = false
                self.positionAtCornerIfNeeded(force: true)
                self.pushProximity(force: true)
            }
        case "refreshProximity":
            DispatchQueue.main.async { [weak self] in
                self?.pushProximity(force: true)
            }
        default:
            break
        }
    }
}
