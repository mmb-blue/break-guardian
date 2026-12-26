import AppKit
import Foundation
import WebKit

final class QAMessageRecorder: NSObject, WKScriptMessageHandler {
    var messages: [[String: Any]] = []
    func userContentController(_ userContentController: WKUserContentController, didReceive message: WKScriptMessage) {
        if let dict = message.body as? [String: Any] {
            messages.append(dict)
        }
    }
    func clear() { messages.removeAll() }
    func count(of type: String) -> Int {
        messages.filter { ($0["type"] as? String) == type }.count
    }
    func last(of type: String) -> [String: Any]? {
        messages.last { ($0["type"] as? String) == type }
    }
}

final class QARunner: NSObject, WKNavigationDelegate {
    private let window: NSWindow
    private let webView: WKWebView
    private let recorder = QAMessageRecorder()
    private var loaded = false
    private let uiDir: URL
    private let scratchDir: URL

    init(uiDir: URL, scratchDir: URL) {
        self.uiDir = uiDir
        self.scratchDir = scratchDir
        let rect = NSRect(x: 0, y: 0, width: 256, height: 40)
        self.window = NSWindow(contentRect: rect, styleMask: [.borderless], backing: .buffered, defer: false)
        self.window.isOpaque = false
        self.window.backgroundColor = .clear

        let cfg = WKWebViewConfiguration()
        cfg.userContentController.add(recorder, name: "guardian")
        cfg.userContentController.add(recorder, name: "companion")
        self.webView = WKWebView(frame: rect, configuration: cfg)
        self.webView.setValue(false, forKey: "drawsBackground")
        self.window.contentView = self.webView
        super.init()
        self.webView.navigationDelegate = self
    }

    func webView(_ webView: WKWebView, didFinish navigation: WKNavigation!) {
        loaded = true
    }

    private func waitUntil(_ timeout: TimeInterval = 5.0, condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            RunLoop.current.run(mode: .default, before: Date().addingTimeInterval(0.02))
            if condition() { return true }
        }
        return condition()
    }

    private func eval(_ js: String) -> Any? {
        var done = false
        var result: Any?
        var err: Error?
        webView.evaluateJavaScript(js) { res, e in
            result = res
            err = e
            done = true
        }
        _ = waitUntil(3.0) { done }
        if let err = err {
            fail("JS error running `\(js.prefix(80))`: \(err)")
        }
        return result
    }

    private func snapshot(_ name: String) {
        var done = false
        let cfg = WKSnapshotConfiguration()
        webView.takeSnapshot(with: cfg) { img, err in
            if let img = img,
               let tiff = img.tiffRepresentation,
               let rep = NSBitmapImageRep(data: tiff),
               let png = rep.representation(using: .png, properties: [:]) {
                let url = self.scratchDir.appendingPathComponent(name)
                try? png.write(to: url)
            } else if let err = err {
                fputs("⚠️ snapshot \(name) error: \(err)\n", stderr)
            }
            done = true
        }
        _ = waitUntil(3.0) { done }
    }

    private func fail(_ msg: String) -> Never {
        fputs("❌ QA FAIL: \(msg)\n", stderr)
        exit(1)
    }

    private func assert(_ cond: Bool, _ msg: String) {
        if !cond { fail(msg) }
    }

    func runAll() {
        // 0. Native audio & sprite checks
        assert(NSSound(named: NSSound.Name("Glass")) != nil, "macOS system sound 'Glass' should exist")
        assert(NSSound(named: NSSound.Name("Hero")) != nil, "macOS system sound 'Hero' should exist")
        let spriteURL = uiDir.appendingPathComponent("assets/bunny-sprites.png")
        assert(FileManager.default.fileExists(atPath: spriteURL.path), "bunny-sprites.png must exist")
        let foxSpriteURL = uiDir.appendingPathComponent("assets/fox-sprites.png")
        assert(FileManager.default.fileExists(atPath: foxSpriteURL.path), "fox-sprites.png must exist")
        let burrowURL = uiDir.appendingPathComponent("assets/burrow.png")
        assert(FileManager.default.fileExists(atPath: burrowURL.path), "burrow.png must exist")

        // 1. Load index.html
        let indexURL = uiDir.appendingPathComponent("index.html")
        webView.loadFileURL(indexURL, allowingReadAccessTo: uiDir)
        assert(waitUntil(5.0) { self.loaded }, "index.html did not finish loading")
        _ = waitUntil(0.25) { self.recorder.count(of: "resize") > 0 }

        // Test 1: Initial Sleep + Wake Box Hover + Default EN + Live Switch to FR + Static NotchNook Bezel
        let initMood = eval("document.querySelector('#pill-bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        let initText = eval("document.getElementById('pill-text')?.textContent") as? String
        assert(initMood == "sleep", "Expected initial mood 'sleep', got \(initMood ?? "nil")")
        assert(initText == "Zzz", "Expected initial pillText 'Zzz', got \(initText ?? "nil")")

        // Verify default English wake prompt first
        _ = eval("window.BreakGuardianHost.setProximity(true);")
        _ = waitUntil(0.1) { false }
        let enWakeText = eval("document.getElementById('pill-text')?.textContent") as? String
        assert(enWakeText == "Ready?", "Expected default EN wake pillText 'Ready?', got \(enWakeText ?? "nil")")
        _ = eval("window.BreakGuardianHost.setProximity(false);")

        // Switch dynamically to French via host payload & verify wake prompt
        _ = eval("window.BreakGuardianHost.applyHostState({ language: 'fr' });")
        _ = eval("window.BreakGuardianHost.setProximity(true);")
        _ = waitUntil(0.15) { false }
        let wakeMood = eval("document.querySelector('#pill-bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        let wakeText = eval("document.getElementById('pill-text')?.textContent") as? String
        assert(wakeMood == "listening", "Expected wake mood 'listening', got \(wakeMood ?? "nil")")
        assert(wakeText == "Prêt ?", "Expected FR wake pillText 'Prêt ?', got \(wakeText ?? "nil")")

        let pathD = eval("document.getElementById('nook-liquid-path')?.getAttribute('d')") as? String ?? ""
        assert(pathD.hasPrefix("M 12,0 L 244,0"), "Top NotchNook rim MUST stay crisp at y=0, got: \(pathD)")
        let svgTop = eval("document.getElementById('nook-liquid-svg')?.getBoundingClientRect().top") as? Double ?? -1
        assert(abs(svgTop) < 0.5, "SVG top rect must be flush at y=0, got \(svgTop)")
        snapshot("qa_1_wake_pill.png")

        // Test 2: Expand Card & verify single-pass geometry + no resize loop
        recorder.clear()
        _ = eval("window.BreakGuardianHost.openFromHost();")
        assert(waitUntil(1.0) { self.recorder.last(of: "resize")?["expanded"] as? Bool == true }, "Expected expanded resize message")
        let resizeMsg = recorder.last(of: "resize")!
        let cardW = (resizeMsg["width"] as? NSNumber)?.doubleValue ?? 0
        let cardH = (resizeMsg["height"] as? NSNumber)?.doubleValue ?? 0
        assert(cardW == 360 && cardH >= 200, "Unexpected expanded size: \(cardW)x\(cardH)")
        window.setFrame(NSRect(x: 0, y: 0, width: cardW, height: cardH), display: true)
        webView.frame = NSRect(x: 0, y: 0, width: cardW, height: cardH)
        _ = waitUntil(0.2) { false }
        let cardViewOverflow = eval("document.getElementById('card-view').scrollWidth > document.getElementById('card-view').clientWidth") as? Bool ?? true
        assert(!cardViewOverflow, "Expanded #card-view must not horizontally overflow")
        snapshot("qa_2_expanded_idle.png")

        // Test 3: Direct Pause -> Wake on Approach During Pause + 3m Chime + Passer en dodo + Sortir le lapin
        recorder.clear()
        _ = eval("document.querySelector('[data-mode=\"pause\"]').click();")
        let pauseBtnTxt = eval("document.getElementById('btn-start').textContent") as? String
        assert(pauseBtnTxt == "Lancer la pause", "Expected 'Lancer la pause', got \(pauseBtnTxt ?? "nil")")

        _ = eval("document.getElementById('btn-start').click();")
        assert(waitUntil(0.5) { self.recorder.count(of: "startPause") == 1 }, "startPause message not posted")
        window.setFrame(NSRect(x: 0, y: 0, width: 256, height: 40), display: true)
        webView.frame = NSRect(x: 0, y: 0, width: 256, height: 40)
        _ = waitUntil(0.1) { false }

        // Pause < 180s resting vs hovering -> MUST wake into 'listening'!
        let pauseSleepMood = eval("document.querySelector('#pill-bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        assert(pauseSleepMood == "pause", "Expected pause mood before hover, got \(pauseSleepMood ?? "nil")")

        _ = eval("window.BreakGuardianHost.setProximity(true);")
        _ = waitUntil(0.15) { false }
        let pauseWakeMood = eval("document.querySelector('#pill-bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        assert(pauseWakeMood == "listening", "BUNNY MUST WAKE ON APPROACH DURING PAUSE! Got \(pauseWakeMood ?? "nil")")
        snapshot("qa_3_pause_wake.png")

        // Resize dedupe check across >1.1s timer tick (no extra resize messages while collapsed)
        recorder.clear()
        _ = waitUntil(1.15) { false }
        assert(recorder.count(of: "resize") == 0, "1s timer tick must NOT spam duplicate resize messages (got \(recorder.count(of: "resize")))")

        // Expand pause card -> check Passer en dodo + Sortir le lapin
        _ = eval("window.BreakGuardianHost.openFromHost();")
        _ = waitUntil(0.5) { self.recorder.last(of: "resize")?["expanded"] as? Bool == true }
        if let r = recorder.last(of: "resize"),
           let w = (r["width"] as? NSNumber)?.doubleValue,
           let h = (r["height"] as? NSNumber)?.doubleValue {
            window.setFrame(NSRect(x: 0, y: 0, width: w, height: h), display: true)
            webView.frame = NSRect(x: 0, y: 0, width: w, height: h)
        }
        _ = waitUntil(0.15) { false }
        let sleepBtnVisible = eval("document.getElementById('btn-pause-sleep').getBoundingClientRect().height > 10") as? Bool ?? false
        assert(sleepBtnVisible, "#btn-pause-sleep ('Passer en dodo') must be visible during pause")

        recorder.clear()
        _ = eval("document.getElementById('card-bunny-btn').click();")
        assert(waitUntil(0.5) { self.recorder.count(of: "toggleCompanion") == 1 }, "toggleCompanion out=true must post")
        assert(recorder.last(of: "toggleCompanion")?["out"] as? Bool == true, "Expected companion out=true")
        let cardBurrowVisible = eval("!document.getElementById('card-burrow-slot').classList.contains('is-hidden')") as? Bool ?? false
        assert(cardBurrowVisible, "Card burrow artwork must be visible when bunny is popped out")
        snapshot("qa_4_pause_card.png")

        // Collapse while bunny is out -> pill must display burrow instead of ghost bunny
        _ = eval("window.BreakGuardianHost.collapse();")
        _ = waitUntil(0.4) { self.recorder.last(of: "resize")?["expanded"] as? Bool == false }
        window.setFrame(NSRect(x: 0, y: 0, width: 256, height: 40), display: true)
        webView.frame = NSRect(x: 0, y: 0, width: 256, height: 40)
        _ = waitUntil(0.15) { false }
        let pillBurrowVisible = eval("!document.getElementById('pill-burrow-img').classList.contains('is-hidden')") as? Bool ?? false
        assert(pillBurrowVisible, "Pill burrow artwork must be visible when bunny is popped out")
        snapshot("qa_7_pill_burrow.png")

        // Re-open and dock bunny back into island
        _ = eval("window.BreakGuardianHost.openFromHost();")
        _ = waitUntil(0.5) { self.recorder.last(of: "resize")?["expanded"] as? Bool == true }
        if let r = recorder.last(of: "resize"),
           let w = (r["width"] as? NSNumber)?.doubleValue,
           let h = (r["height"] as? NSNumber)?.doubleValue {
            window.setFrame(NSRect(x: 0, y: 0, width: w, height: h), display: true)
            webView.frame = NSRect(x: 0, y: 0, width: w, height: h)
        }
        _ = eval("document.getElementById('card-bunny-btn').click();")
        assert(waitUntil(0.5) { self.recorder.count(of: "toggleCompanion") == 2 }, "toggleCompanion out=false must post")

        _ = eval("document.getElementById('btn-pause-sleep').click();")
        assert(waitUntil(0.5) { self.recorder.count(of: "goToSleep") == 1 }, "Passer en dodo must post goToSleep")

        // Test 4: Focus mode -> Wake on Approach During Focus (perked ears in EVERY mode)
        _ = eval("window.BreakGuardianHost.openFromHost();")
        _ = waitUntil(0.5) { self.recorder.last(of: "resize")?["expanded"] as? Bool == true }
        _ = eval("document.querySelector('[data-minutes=\"25\"]').click(); document.getElementById('btn-start').click();")
        _ = waitUntil(0.4) { self.recorder.last(of: "resize")?["expanded"] as? Bool == false }
        window.setFrame(NSRect(x: 0, y: 0, width: 256, height: 40), display: true)
        webView.frame = NSRect(x: 0, y: 0, width: 256, height: 40)
        let focusMoodRest = eval("document.querySelector('#pill-bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        assert(focusMoodRest == "focus", "Expected focus mood at rest, got \(focusMoodRest ?? "nil")")
        _ = eval("window.BreakGuardianHost.setProximity(true);")
        _ = waitUntil(0.1) { false }
        let focusWakeMood = eval("document.querySelector('#pill-bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        assert(focusWakeMood == "listening", "BUNNY MUST PERK EARS ON APPROACH DURING FOCUS! Got \(focusWakeMood ?? "nil")")
        _ = eval("window.BreakGuardianHost.setProximity(false);")

        // Capture expanded Focus card + Landing card + Lunch card
        _ = eval("window.BreakGuardianHost.openFromHost();")
        _ = waitUntil(0.5) { self.recorder.last(of: "resize")?["expanded"] as? Bool == true }
        if let r = recorder.last(of: "resize"),
           let w = (r["width"] as? NSNumber)?.doubleValue,
           let h = (r["height"] as? NSNumber)?.doubleValue {
            window.setFrame(NSRect(x: 0, y: 0, width: w, height: h), display: true)
            webView.frame = NSRect(x: 0, y: 0, width: w, height: h)
        }
        _ = waitUntil(0.15) { false }
        snapshot("qa_10_focus_card.png")
        _ = eval("document.getElementById('btn-cancel-block').click();")
        _ = waitUntil(0.4) { self.recorder.last(of: "resize")?["expanded"] as? Bool == false }
        window.setFrame(NSRect(x: 0, y: 0, width: 256, height: 40), display: true)
        webView.frame = NSRect(x: 0, y: 0, width: 256, height: 40)

        // Lunch prompt card (when collapsed, triggerLunch shows Déj ? and skip-today button exists)
        _ = eval("window.BreakGuardianHost.applyHostState({ lunchAvailable: true, lunchDoneToday: false, triggerLunch: true }); window.BreakGuardianHost.openFromHost();")
        _ = waitUntil(0.5) { self.recorder.last(of: "resize")?["expanded"] as? Bool == true }
        if let r = recorder.last(of: "resize"),
           let w = (r["width"] as? NSNumber)?.doubleValue,
           let h = (r["height"] as? NSNumber)?.doubleValue {
            window.setFrame(NSRect(x: 0, y: 0, width: w, height: h), display: true)
            webView.frame = NSRect(x: 0, y: 0, width: w, height: h)
        }
        _ = waitUntil(0.15) { false }
        let lunchSkipVisible = eval("!document.getElementById('btn-lunch-skip-today').classList.contains('is-hidden')") as? Bool ?? false
        assert(lunchSkipVisible, "Lunch prompt must expose #btn-lunch-skip-today")
        snapshot("qa_12_lunch_card.png")
        _ = eval("document.getElementById('btn-lunch-later').click();")
        _ = waitUntil(0.4) { self.recorder.last(of: "resize")?["expanded"] as? Bool == false }
        window.setFrame(NSRect(x: 0, y: 0, width: 256, height: 40), display: true)
        webView.frame = NSRect(x: 0, y: 0, width: 256, height: 40)

        // Free / Companion mode E2E: launch, verify open timer without progress bar, finish -> interstitial -> sleep
        recorder.clear()
        _ = eval("window.BreakGuardianHost.openFromHost();")
        _ = waitUntil(0.4) { self.recorder.last(of: "resize")?["expanded"] as? Bool == true }
        // Lunch trigger MUST NOT hijack expanded launch panel
        _ = eval("window.BreakGuardianHost.applyHostState({ lunchAvailable: true, lunchDoneToday: false, triggerLunch: true });")
        let stillOnIdle = eval("!document.getElementById('panel-idle').classList.contains('is-hidden')") as? Bool ?? false
        assert(stillOnIdle, "triggerLunch must NOT hijack open panel-idle")
        _ = eval("document.querySelector('[data-mode=\"free\"]').click();")
        let freeWorkRowVisible = eval("!document.getElementById('work-mode-row').classList.contains('is-hidden')") as? Bool ?? false
        assert(freeWorkRowVisible, "Free companion mode must keep Off-screen toggle available for silent-sleep opt-out")
        _ = eval("document.getElementById('btn-start').click();")
        _ = waitUntil(0.4) { self.recorder.last(of: "resize")?["expanded"] as? Bool == false }
        assert(recorder.count(of: "startFree") >= 1, "Starting Free mode must emit startFree")
        let autoFoxToggle = recorder.last(of: "toggleCompanion")
        assert((autoFoxToggle?["out"] as? Bool) == true && (autoFoxToggle?["species"] as? String) == "fox", "Starting Free mode must auto-pop out fox companion")
        _ = eval("window.BreakGuardianHost.openFromHost();")
        _ = waitUntil(0.4) { self.recorder.last(of: "resize")?["expanded"] as? Bool == true }
        let freeProgressHidden = eval("document.getElementById('active-progress-track').classList.contains('is-hidden')") as? Bool ?? false
        let freeSleepBtnTxt = eval("document.getElementById('btn-cancel-block').textContent") as? String
        let freeBurrowShown = eval("!document.getElementById('card-burrow-slot').classList.contains('is-hidden') && document.getElementById('card-bunny-slot').classList.contains('is-hidden')") as? Bool ?? false
        assert(freeProgressHidden, "Free mode must hide progress bar")
        assert(freeSleepBtnTxt == "Passer en dodo", "Free mode secondary button must say 'Passer en dodo', got \(freeSleepBtnTxt ?? "nil")")
        assert(freeBurrowShown, "Free mode card must show fixed burrow")
        // Hide fox via burrow click (screen sharing): burrow MUST stay fixed (never bring back a bunny!)
        recorder.clear()
        _ = eval("document.getElementById('card-bunny-btn').click();")
        assert(waitUntil(0.4) { self.recorder.count(of: "toggleCompanion") == 1 }, "Clicking burrow in Free mode must toggle fox visibility")
        assert((recorder.last(of: "toggleCompanion")?["out"] as? Bool) == false && (recorder.last(of: "toggleCompanion")?["species"] as? String) == "fox", "Burrow click must hide fox")
        let burrowStillFixed = eval("!document.getElementById('card-burrow-slot').classList.contains('is-hidden') && !document.getElementById('pill-burrow-img').classList.contains('is-hidden')") as? Bool ?? false
        assert(burrowStillFixed, "Burrow must remain fixed in card & pill even when fox is hidden")
        _ = eval("document.getElementById('btn-finish').click();")
        let freeInterHint = eval("document.getElementById('summary-hint').textContent") as? String
        assert(freeInterHint == "Session libre", "Finishing Free mode must enter interstitial with 'Session libre', got \(freeInterHint ?? "nil")")
        _ = eval("document.getElementById('btn-sleep-instead').click();")
        _ = waitUntil(0.4) { self.recorder.last(of: "resize")?["expanded"] as? Bool == false }
        window.setFrame(NSRect(x: 0, y: 0, width: 256, height: 40), display: true)
        webView.frame = NSRect(x: 0, y: 0, width: 256, height: 40)

        // Test 5: Drink button increments water and updates mood
        recorder.clear()
        _ = eval("document.getElementById('pill-water-btn').click();")
        assert(waitUntil(0.5) { self.recorder.count(of: "drink") == 1 }, "Water click must post drink")
        let drinkMood = eval("document.querySelector('#pill-bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        assert(drinkMood == "drink", "Bunny must drink when +1 verre clicked, got \(drinkMood ?? "nil")")
        snapshot("qa_8_drink_pill.png")

        // Test 5b: Away recovery card stays pinned under collapseIfNotTyping and renders cleanly
        _ = eval("window.BreakGuardianHost.openFromHost(); document.querySelector('[data-minutes=\"25\"]').click(); document.getElementById('btn-start').click();")
        _ = waitUntil(0.4) { self.recorder.last(of: "resize")?["expanded"] as? Bool == false }
        _ = eval("window.BreakGuardianHost.enterStillThereCheckin(300, 60);")
        _ = waitUntil(0.5) { self.recorder.last(of: "resize")?["expanded"] as? Bool == true }
        if let r = recorder.last(of: "resize"),
           let w = (r["width"] as? NSNumber)?.doubleValue,
           let h = (r["height"] as? NSNumber)?.doubleValue {
            window.setFrame(NSRect(x: 0, y: 0, width: w, height: h), display: true)
            webView.frame = NSRect(x: 0, y: 0, width: w, height: h)
        }
        _ = eval("window.BreakGuardianHost.collapseIfNotTyping();")
        _ = waitUntil(0.15) { false }
        let stillThereVisible = eval("!document.getElementById('still-there-box').classList.contains('is-hidden')") as? Bool ?? false
        let stillTherePinned = eval("document.getElementById('island-root').classList.contains('is-expanded')") as? Bool ?? false
        assert(stillThereVisible && stillTherePinned, "Still There prompt must render visible and stay pinned open")
        snapshot("qa_10_still_there.png")
        _ = eval("document.getElementById('btn-still-there-craft').click();")
        _ = waitUntil(0.3) { self.recorder.last(of: "resize")?["expanded"] as? Bool == false }
        assert(recorder.count(of: "stillThereCraftMode") >= 1, "Clicking Craft mode button must emit stillThereCraftMode")

        _ = eval("window.BreakGuardianHost.enterAwayRecovery(300);")
        _ = waitUntil(0.5) { self.recorder.last(of: "resize")?["expanded"] as? Bool == true }
        if let r = recorder.last(of: "resize"),
           let w = (r["width"] as? NSNumber)?.doubleValue,
           let h = (r["height"] as? NSNumber)?.doubleValue {
            window.setFrame(NSRect(x: 0, y: 0, width: w, height: h), display: true)
            webView.frame = NSRect(x: 0, y: 0, width: w, height: h)
        }
        _ = eval("window.BreakGuardianHost.collapseIfNotTyping();")
        _ = waitUntil(0.15) { false }
        let awayPinned = eval("document.getElementById('island-root').classList.contains('is-expanded')") as? Bool ?? false
        let awayCraftBtnVisible = eval("!document.getElementById('btn-away-craft').classList.contains('is-hidden')") as? Bool ?? false
        assert(awayPinned && awayCraftBtnVisible, "Away recovery panel must stay pinned open and expose btn-away-craft")
        snapshot("qa_9_away_card.png")
        _ = eval("document.getElementById('btn-away-craft').click();")
        _ = waitUntil(0.4) { self.recorder.last(of: "resize")?["expanded"] as? Bool == false }
        let craftResume = recorder.last(of: "resumeAfterAway")
        assert((craftResume?["craftMode"] as? Bool) == true, "Clicking btn-away-craft must emit resumeAfterAway with craftMode=true")
        _ = eval("window.BreakGuardianHost.enterAwayRecovery(300);")
        _ = waitUntil(0.4) { self.recorder.last(of: "resize")?["expanded"] as? Bool == true }
        _ = eval("document.getElementById('btn-away-cancel').click();")
        _ = waitUntil(0.4) { self.recorder.last(of: "resize")?["expanded"] as? Bool == false }

        // Test 6: Companion window stays strictly in current hostMood (never switches to sleep during focus), perks ears on hover, and has zero ambientFloat
        loaded = false
        window.setFrame(NSRect(x: 0, y: 0, width: 144, height: 132), display: true)
        webView.frame = NSRect(x: 0, y: 0, width: 144, height: 132)
        webView.loadFileURL(uiDir.appendingPathComponent("companion.html"), allowingReadAccessTo: uiDir)
        assert(waitUntil(5.0) { self.loaded }, "companion.html did not finish loading")
        _ = eval("window.CompanionHost.sync({ mood: 'focus', timer: '24:19' });")
        _ = waitUntil(0.25) { false }
        let compFocusMood = eval("document.querySelector('#bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        assert(compFocusMood == "focus", "Companion MUST keep current focus mood (never sleep randomly), got \(compFocusMood ?? "nil")")
        let hasAmbientFloat = eval("getComputedStyle(document.getElementById('dock-btn')).animationName") as? String ?? "none"
        assert(hasAmbientFloat == "none", "Companion must NOT float outside sprite animations, got animationName=\(hasAmbientFloat)")
        _ = eval("document.querySelector('.stage').dispatchEvent(new Event('mouseenter'));")
        let compHoverMood = eval("document.querySelector('#bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        assert(compHoverMood == "listening", "Companion ears MUST perk up on hover, got \(compHoverMood ?? "nil")")
        _ = eval("document.querySelector('.stage').dispatchEvent(new Event('mouseleave'));")
        let compLeaveMood = eval("document.querySelector('#bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        assert(compLeaveMood == "focus", "Companion must return to focus after hover leave, got \(compLeaveMood ?? "nil")")

        // Verify setProximity(false, false) clears stuck mouseenter isHovering even without mouseleave
        _ = eval("document.querySelector('.stage').dispatchEvent(new Event('mouseenter')); window.CompanionHost.setProximity(false, false);")
        let compUnstuckMood = eval("document.querySelector('#bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        assert(compUnstuckMood == "focus", "setProximity(false, false) MUST clear stuck mouseenter hovering state, got \(compUnstuckMood ?? "nil")")

        // Verify snap-to-corner concentric circle button emits resetCorner without docking back
        recorder.clear()
        _ = eval("document.getElementById('reset-corner-btn').click();")
        assert(waitUntil(0.5) { self.recorder.count(of: "resetCorner") == 1 && self.recorder.count(of: "dockBack") == 0 }, "Reset corner button must emit resetCorner without dockBack")

        // Approach wake on detached companion (pill text always visible; reset button appears only on hover)
        _ = eval("window.CompanionHost.setProximity(false, false);")
        _ = waitUntil(0.18) { false }
        let idleHoverBarOpacity = eval("getComputedStyle(document.querySelector('.hover-bar')).opacity") as? String ?? "0"
        let idleResetOpacity = eval("getComputedStyle(document.getElementById('reset-corner-btn')).opacity") as? String ?? "1"
        assert(idleHoverBarOpacity == "1", "Companion text pill must remain visible even when not hovering, got opacity=\(idleHoverBarOpacity)")
        assert(idleResetOpacity == "0", "Companion reset button must stay hidden when not hovering, got opacity=\(idleResetOpacity)")

        _ = eval("document.querySelector('.hover-bar').style.transition = 'none'; document.getElementById('reset-corner-btn').style.transition = 'none'; window.CompanionHost.setProximity(true, true);")
        _ = waitUntil(0.15) { false }
        let hoverPillText = eval("document.getElementById('hover-pill')?.textContent") as? String ?? ""
        assert(hoverPillText == "24:19", "Companion hover pill must show pure timer without 'dock back'/'rentrer', got '\(hoverPillText)'")
        let hoverBarOpacity = eval("getComputedStyle(document.querySelector('.hover-bar')).opacity") as? String ?? "0"
        assert(hoverBarOpacity == "1", "Companion hover bar must become visible on .is-hovering, got opacity=\(hoverBarOpacity)")
        let hoverResetOpacity = eval("getComputedStyle(document.getElementById('reset-corner-btn')).opacity") as? String ?? "0"
        let hoverResetWidth = eval("document.getElementById('reset-corner-btn').getBoundingClientRect().width") as? Double ?? 0
        assert(hoverResetOpacity == "1" && hoverResetWidth >= 21.5, "Companion reset button must reveal at full width on hover, got opacity=\(hoverResetOpacity) width=\(hoverResetWidth)")
        let hoverBarOverflow = eval("document.querySelector('.hover-bar').getBoundingClientRect().right > 144") as? Bool ?? true
        assert(!hoverBarOverflow, "Companion hover bar + reset button must fit within 144px panel")
        snapshot("qa_5b_companion_hover.png")
        _ = eval("window.CompanionHost.setProximity(true, false);")
        _ = waitUntil(0.12) { false }
        let compApproachMood = eval("document.querySelector('#bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        let compApproachHoverClass = eval("document.querySelector('.stage').classList.contains('is-hovering')") as? Bool ?? true
        let compApproachPillOpacity = eval("getComputedStyle(document.querySelector('.hover-bar')).opacity") as? String ?? "0"
        let compApproachResetOpacity = eval("getComputedStyle(document.getElementById('reset-corner-btn')).opacity") as? String ?? "1"
        assert(compApproachMood == "listening", "Companion MUST enter listening/interrogation on approach, got \(compApproachMood ?? "nil")")
        assert(!compApproachHoverClass, "Approach alone must not force .is-hovering pill")
        assert(compApproachPillOpacity == "1", "Approach state must keep text pill visible, got opacity=\(compApproachPillOpacity)")
        assert(compApproachResetOpacity == "0", "Approach alone must keep reset button hidden, got opacity=\(compApproachResetOpacity)")
        _ = eval("document.querySelector('.hover-bar').style.transition = ''; document.getElementById('reset-corner-btn').style.transition = ''; window.CompanionHost.setProximity(false, false);")
        _ = waitUntil(0.15) { false }
        let compApproachLeaveMood = eval("document.querySelector('#bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        assert(compApproachLeaveMood == "focus", "Companion must return to focus after leaving approach box, got \(compApproachLeaveMood ?? "nil")")
        snapshot("qa_5_companion.png")

        // Verify draggable desktop bunny: drag > 4px emits dragStart + dragMove + dragEnd (no dockBack), normal click emits dockBack
        recorder.clear()
        _ = eval("""
            const dockEl = document.getElementById('dock-btn');
            dockEl.dispatchEvent(new PointerEvent('pointerdown', { pointerId: 1, button: 0, screenX: 100, screenY: 100, bubbles: true }));
            dockEl.dispatchEvent(new PointerEvent('pointermove', { pointerId: 1, button: 0, screenX: 122, screenY: 114, bubbles: true }));
            dockEl.dispatchEvent(new PointerEvent('pointerup', { pointerId: 1, button: 0, screenX: 122, screenY: 114, bubbles: true }));
            dockEl.click();
        """)
        assert(waitUntil(0.5) {
            self.recorder.count(of: "dragStart") == 1 &&
            self.recorder.count(of: "dragMove") >= 1 &&
            self.recorder.count(of: "dragEnd") == 1
        }, "Dragging companion bunny must post dragStart, dragMove, and dragEnd")
        assert(recorder.count(of: "dockBack") == 0, "Dragging companion bunny must NOT trigger dockBack on mouseup click")
        recorder.clear()
        _ = eval("setTimeout(() => { document.getElementById('dock-btn').click(); }, 150);")
        assert(waitUntil(0.6) { self.recorder.count(of: "dockBack") == 1 }, "Clicking companion bunny without drag must post dockBack")

        // Lunch carrot sprite row (7th row -> backgroundPosition 0% 100%)
        _ = eval("window.CompanionHost.sync({ mood: 'lunch', timer: 'Déj ?' });")
        _ = waitUntil(0.15) { false }
        let compLunchMood = eval("document.querySelector('#bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        assert(compLunchMood == "lunch", "Companion must display lunch carrot mood, got \(compLunchMood ?? "nil")")
        snapshot("qa_6_companion_lunch.png")

        // Test 6b: Fox Companion Mode (v2.8.0) — identical 88x88 size, zero CSS filters, naked at rest, hover-only bar, pet & water bowl click, no listening on proximity
        _ = eval("document.querySelector('.hover-bar').style.transition = 'none'; document.getElementById('reset-corner-btn').style.transition = 'none';")
        _ = eval("window.CompanionHost.sync({ species: 'fox', mood: 'chill', phase: 'free', timer: '12:34', language: 'fr' }); window.CompanionHost.setProximity(false, false);")
        _ = waitUntil(0.18) { false }
        let foxSpeciesAttr = eval("document.querySelector('.stage')?.getAttribute('data-species')") as? String
        let foxSpriteExists = eval("Boolean(document.querySelector('#bunny-slot .fox-sprite')) && !document.querySelector('#bunny-slot .bunny-sprite')") as? Bool ?? false
        let foxWidth = eval("document.querySelector('#bunny-slot .fox-sprite')?.getBoundingClientRect().width") as? Double ?? 0
        let foxHeight = eval("document.querySelector('#bunny-slot .fox-sprite')?.getBoundingClientRect().height") as? Double ?? 0
        let foxFilter = eval("getComputedStyle(document.querySelector('#bunny-slot .fox-sprite')).filter") as? String ?? ""
        let foxIdleBarOpacity = eval("getComputedStyle(document.querySelector('.hover-bar')).opacity") as? String ?? "1"
        assert(foxSpeciesAttr == "fox" && foxSpriteExists, "Fox companion must switch to .fox-sprite inside #bunny-slot")
        assert(abs(foxWidth - 88.0) < 1.0 && abs(foxHeight - 88.0) < 1.0, "Fox must match bunny 88x88 size, got \(foxWidth)x\(foxHeight)")
        assert(foxFilter == "none", "Fox sprite MUST have zero CSS tint/sepia/hue filters, got filter=\(foxFilter)")
        assert(foxIdleBarOpacity == "0", "Fox must be naked at rest (hover-bar opacity 0), got \(foxIdleBarOpacity)")
        snapshot("qa_18_fox_chill.png")

        // Hover reveals [timer] [◉] while keeping fox mood strictly untouched (NO listening!)
        _ = eval("window.CompanionHost.setProximity(true, true);")
        _ = waitUntil(0.12) { false }
        let foxHoverBarOpacity = eval("getComputedStyle(document.querySelector('.hover-bar')).opacity") as? String ?? "0"
        let foxHoverMood = eval("document.querySelector('#bunny-slot .fox-sprite')?.getAttribute('data-mood')") as? String
        let foxHoverResetWidth = eval("document.getElementById('reset-corner-btn').getBoundingClientRect().width") as? Double ?? 0
        assert(foxHoverBarOpacity == "1" && foxHoverResetWidth >= 21.5, "Fox hover must reveal [timer] [◉], got opacity=\(foxHoverBarOpacity) width=\(foxHoverResetWidth)")
        assert(foxHoverMood == "chill", "Fox hover MUST NOT switch to listening, got \(foxHoverMood ?? "nil")")
        snapshot("qa_19_fox_hover.png")

        // Proximity 100px without direct hover keeps fox naked and never switches to listening
        _ = eval("window.CompanionHost.setProximity(true, false);")
        _ = waitUntil(0.12) { false }
        let foxNearBarOpacity = eval("getComputedStyle(document.querySelector('.hover-bar')).opacity") as? String ?? "1"
        let foxNearMood = eval("document.querySelector('#bunny-slot .fox-sprite')?.getAttribute('data-mood')") as? String
        assert(foxNearBarOpacity == "0" && foxNearMood == "chill", "Fox proximity must stay naked & chill, got bar=\(foxNearBarOpacity) mood=\(foxNearMood ?? "nil")")

        // Click on fox in chill triggers pet (row 2) without dockBack
        recorder.clear()
        _ = eval("window.CompanionHost.setProximity(false, false); document.getElementById('dock-btn').click();")
        _ = waitUntil(0.15) { false }
        let foxPetMood = eval("document.querySelector('#bunny-slot .fox-sprite')?.getAttribute('data-mood')") as? String
        let foxPetRow = eval("document.querySelector('#bunny-slot .fox-sprite')?.getAttribute('data-row')") as? String
        assert(foxPetMood == "pet" && foxPetRow == "2", "Clicking fox must play pet (row 2), got mood=\(foxPetMood ?? "nil") row=\(foxPetRow ?? "nil")")
        assert(recorder.count(of: "dockBack") == 0, "Clicking fox must NEVER emit dockBack")
        snapshot("qa_20_fox_pet.png")

        // Water bowl prompt (row 3 col 0) -> clicking fox emits foxDrink once & plays drinking
        _ = eval("window.CompanionHost.resetLocalActions(); window.CompanionHost.sync({ species: 'fox', mood: 'water', phase: 'free', timer: '50:00', language: 'fr' });")
        _ = waitUntil(0.15) { false }
        let foxWaterRow = eval("document.querySelector('#bunny-slot .fox-sprite')?.getAttribute('data-row')") as? String
        assert(foxWaterRow == "3", "Fox water bowl must display row 3, got \(foxWaterRow ?? "nil")")
        snapshot("qa_21_fox_water.png")

        recorder.clear()
        _ = eval("document.getElementById('dock-btn').click();")
        assert(waitUntil(0.4) { self.recorder.count(of: "foxDrink") == 1 }, "Clicking fox with water bowl must emit foxDrink")
        let foxDrinkingMood = eval("document.querySelector('#bunny-slot .fox-sprite')?.getAttribute('data-mood')") as? String
        assert(foxDrinkingMood == "drinking", "Clicking fox with water bowl must immediately play drinking, got \(foxDrinkingMood ?? "nil")")

        // Curled silent sleep state (row 0)
        _ = eval("window.CompanionHost.resetLocalActions(); window.CompanionHost.sync({ species: 'fox', mood: 'sleep', phase: 'free', timer: '55:00', language: 'fr' });")
        _ = waitUntil(0.15) { false }
        let foxSleepRow = eval("document.querySelector('#bunny-slot .fox-sprite')?.getAttribute('data-row')") as? String
        assert(foxSleepRow == "0", "Fox silent sleep must display row 0, got \(foxSleepRow ?? "nil")")
        snapshot("qa_22_fox_sleep.png")
        _ = eval("document.querySelector('.hover-bar').style.transition = ''; document.getElementById('reset-corner-btn').style.transition = '';")

        // Test 7: First-launch Setup Wizard, Single-screen hiding, Settings gear & zero horizontal overflow
        loaded = false
        window.setFrame(NSRect(x: 0, y: 0, width: 256, height: 40), display: true)
        webView.frame = NSRect(x: 0, y: 0, width: 256, height: 40)
        webView.loadFileURL(uiDir.appendingPathComponent("index.html"), allowingReadAccessTo: uiDir)
        assert(waitUntil(5.0) { self.loaded }, "index.html reload for setup QA failed")
        recorder.clear()
        _ = eval("""
            window.BreakGuardianHost.applyHostState({
              language: 'en',
              hasMusicApp: false,
              musicAppBundleId: '',
              musicAppName: '',
              installedMusicApps: [
                { bundleId: 'com.spotify.client', name: 'Spotify' },
                { bundleId: 'com.apple.Music', name: 'Apple Music' }
              ],
              dailyLogFormat: 'none',
              obsidianDailyDir: '',
              eventLogPath: '~/.break-guardian/events.log',
              screenCount: 1,
              screenLabel: 'Main',
              needsSetup: true
            });
        """)
        assert(waitUntil(0.5) { self.recorder.last(of: "resize")?["expanded"] as? Bool == true }, "Setup wizard must expand panel")
        if let r = recorder.last(of: "resize"),
           let w = (r["width"] as? NSNumber)?.doubleValue,
           let h = (r["height"] as? NSNumber)?.doubleValue {
            window.setFrame(NSRect(x: 0, y: 0, width: w, height: h), display: true)
            webView.frame = NSRect(x: 0, y: 0, width: w, height: h)
        }
        _ = waitUntil(0.15) { false }
        let singleScreenHidden = eval("document.getElementById('btn-switch-screen').classList.contains('is-hidden')") as? Bool ?? false
        assert(singleScreenHidden, "Single screen (screenCount=1) MUST hide screen switch icon")
        let setupOverflow = eval("document.getElementById('card-view').scrollWidth > document.getElementById('card-view').clientWidth") as? Bool ?? true
        assert(!setupOverflow, "Setup wizard must NOT horizontally overflow 360px card")
        snapshot("qa_13_setup_wizard.png")

        // Switch to 2 screens & save wizard -> multi-screen icon appears, gear opens Settings cleanly
        _ = eval("""
            window.BreakGuardianHost.applyHostState({
              screenCount: 2,
              screenIndex: 2,
              screenLabel: 'Display 2',
              updateStatus: { currentVersion: '2.5.0', latestVersion: '2.5.1', updateAvailable: true, state: 'available', message: '' }
            });
            document.getElementById('set-lang-fr').click();
            document.getElementById('set-music-select').value = 'com.spotify.client';
            document.getElementById('set-music-select').dispatchEvent(new Event('change'));
            document.getElementById('btn-settings-save').click();
        """)
        _ = waitUntil(0.2) { false }
        let multiScreenShown = eval("!document.getElementById('btn-switch-screen').classList.contains('is-hidden') && document.getElementById('screen-count-chip').textContent === '2/2'") as? Bool ?? false
        assert(multiScreenShown, "Multi-screen (screenCount=2) MUST reveal screen switch icon and 2/2 chip")
        assert(recorder.last(of: "saveSettings")?["musicAppBundleId"] as? String == "com.spotify.client", "saveSettings must include chosen Spotify bundleId")

        // Footer update pill must be visible when updateAvailable=true outside Settings, fit cleanly, and open Settings on click
        let footerPillVisible = eval("!document.getElementById('btn-footer-update').classList.contains('is-hidden')") as? Bool ?? false
        let footerPillText = eval("document.getElementById('footer-update-label')?.textContent?.trim()") as? String ?? ""
        assert(footerPillVisible && footerPillText == "↑ v2.5.1", "Footer update pill must show '↑ v2.5.1' when updateAvailable=true, got visible=\(footerPillVisible) text='\(footerPillText)'")
        let footerNoOverflow = eval("document.getElementById('card-view').scrollWidth <= document.getElementById('card-view').clientWidth") as? Bool ?? false
        assert(footerNoOverflow, "Card footer with water + update pill + gear must NOT overflow")
        if let r = recorder.last(of: "resize"),
           let w = (r["width"] as? NSNumber)?.doubleValue,
           let h = (r["height"] as? NSNumber)?.doubleValue {
            window.setFrame(NSRect(x: 0, y: 0, width: w, height: h), display: true)
            webView.frame = NSRect(x: 0, y: 0, width: w, height: h)
        }
        snapshot("qa_17_footer_update_pill.png")

        _ = eval("document.getElementById('btn-footer-update').click();")
        _ = waitUntil(0.2) { false }
        let footerPillHiddenInSettings = eval("document.getElementById('btn-footer-update').classList.contains('is-hidden')") as? Bool ?? false
        assert(footerPillHiddenInSettings, "Footer update pill must hide once Settings opens")
        let saveInitiallyDisabled = eval("document.getElementById('btn-settings-save').disabled === true") as? Bool ?? false
        assert(saveInitiallyDisabled, "Save button in Settings must be disabled/dimmed until a setting changes")
        _ = eval("window.BreakGuardianHost.collapse(); window.BreakGuardianHost.collapseIfNotTyping();")
        let settingsStayOpen = eval("document.getElementById('island-root').classList.contains('is-expanded') && !document.getElementById('panel-settings').classList.contains('is-hidden')") as? Bool ?? false
        assert(settingsStayOpen, "Settings panel must stay persistently open on outside-click/hover-out until Cancel or Save")
        let addBtnText = eval("document.getElementById('btn-pick-music')?.textContent?.trim()") as? String ?? ""
        assert(addBtnText == "+ Ajouter…", "Music add button in FR must read '+ Ajouter…', got '\(addBtnText)'")
        let updateDotShown = eval("!document.getElementById('gear-update-dot').classList.contains('is-hidden')") as? Bool ?? false
        assert(updateDotShown, "Gear update notification dot must show when updateAvailable=true")
        let quitBtnVisible = eval("(document.getElementById('btn-quit-app')?.getBoundingClientRect().height ?? 0) > 10") as? Bool ?? false
        assert(quitBtnVisible, "Quit button must be visible inside Settings")
        if let r = recorder.last(of: "resize"),
           let w = (r["width"] as? NSNumber)?.doubleValue,
           let h = (r["height"] as? NSNumber)?.doubleValue {
            window.setFrame(NSRect(x: 0, y: 0, width: w, height: h), display: true)
            webView.frame = NSRect(x: 0, y: 0, width: w, height: h)
        }
        let settingsOverflow = eval("document.getElementById('card-view').scrollWidth > document.getElementById('card-view').clientWidth") as? Bool ?? true
        assert(!settingsOverflow, "Settings card with Quit + Update buttons must NOT horizontally overflow 360px")
        snapshot("qa_14_settings.png")
        recorder.clear()
        _ = eval("document.getElementById('btn-copy-ai-prompt').click();")
        assert(waitUntil(0.5) { self.recorder.count(of: "copyAiSetupPrompt") == 1 }, "Clicking Connect AI Agent button must emit copyAiSetupPrompt")
        recorder.clear()
        _ = eval("document.getElementById('btn-quit-app').click();")
        assert(waitUntil(0.5) { self.recorder.count(of: "quitApp") == 1 }, "Clicking Quit button in Settings must emit quitApp")

        // Test 8: MacBook notched screen (179x32) wraps bunny on left & compact status+water on right, and offsets expanded card below notch
        loaded = false
        window.setFrame(NSRect(x: 0, y: 0, width: 256, height: 40), display: true)
        webView.frame = NSRect(x: 0, y: 0, width: 256, height: 40)
        webView.loadFileURL(uiDir.appendingPathComponent("index.html"), allowingReadAccessTo: uiDir)
        assert(waitUntil(5.0) { self.loaded }, "index.html reload for notch QA failed")
        recorder.clear()
        _ = eval("window.BreakGuardianHost.applyHostState({ language: 'fr', hasNotch: true, notchWidth: 179, notchHeight: 32, screenCount: 1 });")
        assert(waitUntil(0.5) { (self.recorder.last(of: "resize")?["anchorX"] as? NSNumber) != nil }, "Notched screen must emit anchorX")
        if let r = recorder.last(of: "resize"),
           let w = (r["width"] as? NSNumber)?.doubleValue,
           let h = (r["height"] as? NSNumber)?.doubleValue,
           let anchorX = (r["anchorX"] as? NSNumber)?.doubleValue {
            window.setFrame(NSRect(x: 0, y: 0, width: w, height: h), display: true)
            webView.frame = NSRect(x: 0, y: 0, width: w, height: h)
            _ = waitUntil(0.15) { false }
            let notchLeft = anchorX - 179.0 / 2.0
            let notchRight = anchorX + 179.0 / 2.0
            let avatarRight = eval("document.getElementById('pill-avatar').getBoundingClientRect().right") as? Double ?? 999
            let waterHidden = eval("getComputedStyle(document.getElementById('pill-water-btn')).display === 'none'") as? Bool ?? false
            let spacerLeft = eval("document.getElementById('pill-notch-spacer').getBoundingClientRect().left") as? Double ?? -1
            let spacerRight = eval("document.getElementById('pill-notch-spacer').getBoundingClientRect().right") as? Double ?? -1
            let statusLeft = eval("document.getElementById('pill-status').getBoundingClientRect().left") as? Double ?? -1
            let statusRight = eval("document.getElementById('pill-status').getBoundingClientRect().right") as? Double ?? 999
            assert(avatarRight <= notchLeft + 1.0, "Bunny (right=\(avatarRight)) must sit completely left of notch (\(notchLeft))")
            assert(waterHidden, "Collapsed water pill must be hidden on notched display (available on hover in card)")
            assert(abs(spacerLeft - notchLeft) <= 1.5 && abs(spacerRight - notchRight) <= 1.5, "Notch spacer (\(spacerLeft)..\(spacerRight)) must align with physical notch (\(notchLeft)..\(notchRight))")
            assert(statusLeft >= notchRight - 1.0, "Status/timer (left=\(statusLeft)) must sit completely right of notch (\(notchRight))")
            assert(statusRight - notchRight <= 54.0, "Right wing must remain ultra-compact next to notch (used \(statusRight - notchRight)px)")
            snapshot("qa_15_notched_pill.png")

            // Hover wake ("Prêt ?") must NOT resize the fixed wall and must NOT truncate
            recorder.clear()
            _ = eval("window.BreakGuardianHost.setProximity(true);")
            _ = waitUntil(0.15) { false }
            assert(recorder.count(of: "resize") == 0, "Fixed notched wall must NOT move/resize on wake hover")
            let wakeTruncated = eval("document.getElementById('pill-text').scrollWidth > document.getElementById('pill-text').clientWidth + 1") as? Bool ?? true
            assert(!wakeTruncated, "Notched wake pill text ('Prêt ?') must NOT truncate with ellipsis")
            _ = eval("window.BreakGuardianHost.setProximity(false);")
        } else {
            fail("Missing resize payload for notched pill")
        }

        // Expand on notched display and verify card header clears the 32px hardware notch cleanly
        recorder.clear()
        _ = eval("window.BreakGuardianHost.openFromHost();")
        assert(waitUntil(0.5) { self.recorder.last(of: "resize")?["expanded"] as? Bool == true }, "Notched expanded resize missing")
        if let r = recorder.last(of: "resize"),
           let w = (r["width"] as? NSNumber)?.doubleValue,
           let h = (r["height"] as? NSNumber)?.doubleValue {
            window.setFrame(NSRect(x: 0, y: 0, width: w, height: h), display: true)
            webView.frame = NSRect(x: 0, y: 0, width: w, height: h)
            _ = waitUntil(0.15) { false }
            let headerTop = eval("document.querySelector('.card-header').getBoundingClientRect().top") as? Double ?? 0
            assert(headerTop >= 36.0, "Expanded card header (top=\(headerTop)) must clear 32px hardware notch")
            let notchedOverflow = eval("document.getElementById('card-view').scrollWidth > document.getElementById('card-view').clientWidth") as? Bool ?? true
            assert(!notchedOverflow, "Notched expanded #card-view must not horizontally overflow")
            snapshot("qa_16_notched_expanded.png")
        }

        print("✅ ALL WKWEBVIEW + NATIVE QA TESTS PASSED (8/8 suites, 0 regressions)")
    }
}

let args = CommandLine.arguments
let repoDir = URL(fileURLWithPath: args.count > 1 ? args[1] : FileManager.default.currentDirectoryPath)
let scratchDir = URL(fileURLWithPath: args.count > 2 ? args[2] : repoDir.appendingPathComponent("tests/snapshots").path)
try? FileManager.default.createDirectory(at: scratchDir, withIntermediateDirectories: true)

let app = NSApplication.shared
app.setActivationPolicy(.prohibited)
let runner = QARunner(uiDir: repoDir.appendingPathComponent("ui"), scratchDir: scratchDir)
runner.runAll()
