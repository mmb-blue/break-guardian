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
    private var pendingSync: (mood: String, timerText: String, language: String)?
    var onDockRequested: (() -> Void)?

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
        panel.isMovableByWindowBackground = true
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

    func show(onScreenIndex index: Int, mood: String, timerText: String, language: String = "en") {
        currentScreenIndex = index
        let frameOffScreen = !NSScreen.screens.contains { $0.visibleFrame.intersects(panel.frame) }
        positionAtCornerIfNeeded(force: !isVisible || frameOffScreen)
        isVisible = true
        panel.orderFrontRegardless()
        sync(mood: mood, timerText: timerText, language: language)
        startProximityWatch()
    }

    func hide() {
        isVisible = false
        stopProximityWatch()
        DispatchQueue.main.async { [weak self] in
            self?.webView.evaluateJavaScript("window.CompanionHost && window.CompanionHost.setProximity(false, false);", completionHandler: nil)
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
        proximityTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            guard let self = self, self.isVisible else { return }
            self.pushProximity(force: false)
        }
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
        currentScreenIndex = index
        if isVisible {
            positionAtCornerIfNeeded(force: true)
        }
    }

    func sync(mood: String, timerText: String, language: String = "en") {
        guard isVisible else { return }
        pendingSync = (mood, timerText, language)
        guard isLoaded else { return }
        let payload: [String: Any] = ["mood": mood, "timer": timerText, "language": language]
        DispatchQueue.main.async { [weak self] in
            self?.webView.callAsyncJavaScript(
                "window.CompanionHost && window.CompanionHost.sync(payload);",
                arguments: ["payload": payload],
                in: nil,
                in: .page,
                completionHandler: nil
            )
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
        if let pending = pendingSync, isVisible {
            sync(mood: pending.mood, timerText: pending.timerText, language: pending.language)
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
        case "dragBy":
            guard let dx = (body["dx"] as? NSNumber)?.doubleValue,
                  let dy = (body["dy"] as? NSNumber)?.doubleValue,
                  dx.isFinite, dy.isFinite else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
                let size = self.panel.frame.size
                var next = NSPoint(x: self.panel.frame.origin.x + dx, y: self.panel.frame.origin.y - dy)
                let center = NSPoint(x: next.x + size.width * 0.5, y: next.y + size.height * 0.5)
                if let targetScreen = NSScreen.screens.first(where: { $0.frame.contains(center) })
                    ?? NSScreen.screens.first(where: { $0.visibleFrame.intersects(self.panel.frame) })
                    ?? NSScreen.main {
                    let vf = targetScreen.visibleFrame
                    next.x = min(max(next.x, vf.minX), max(vf.minX, vf.maxX - size.width))
                    next.y = min(max(next.y, vf.minY), max(vf.minY, vf.maxY - size.height))
                }
                self.panel.setFrameOrigin(next)
            }
        case "resetCorner":
            DispatchQueue.main.async { [weak self] in
                guard let self = self else { return }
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
