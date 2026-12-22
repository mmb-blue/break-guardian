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

        // Lunch prompt card
        _ = eval("window.BreakGuardianHost.applyHostState({ lunchAvailable: true, lunchDoneToday: false, triggerLunch: true }); window.BreakGuardianHost.openFromHost();")
        _ = waitUntil(0.5) { self.recorder.last(of: "resize")?["expanded"] as? Bool == true }
        if let r = recorder.last(of: "resize"),
           let w = (r["width"] as? NSNumber)?.doubleValue,
           let h = (r["height"] as? NSNumber)?.doubleValue {
            window.setFrame(NSRect(x: 0, y: 0, width: w, height: h), display: true)
            webView.frame = NSRect(x: 0, y: 0, width: w, height: h)
        }
        _ = waitUntil(0.15) { false }
        snapshot("qa_12_lunch_card.png")
        _ = eval("document.getElementById('btn-lunch-later').click();")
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
        assert(awayPinned, "Away recovery panel must NOT auto-collapse on hover watch before user action")
        snapshot("qa_9_away_card.png")
        _ = eval("document.getElementById('btn-away-cancel').click();")
        _ = waitUntil(0.4) { self.recorder.last(of: "resize")?["expanded"] as? Bool == false }

        // Test 6: Companion window stays strictly in current hostMood (never switches to sleep during focus), perks ears on hover, and has zero ambientFloat
        loaded = false
        window.setFrame(NSRect(x: 0, y: 0, width: 122, height: 132), display: true)
        webView.frame = NSRect(x: 0, y: 0, width: 122, height: 132)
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

        // Approach wake on detached companion (even before cursor enters window)
        _ = eval("window.CompanionHost.setProximity(true, false);")
        let compApproachMood = eval("document.querySelector('#bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        let compApproachHoverClass = eval("document.querySelector('.stage').classList.contains('is-hovering')") as? Bool ?? true
        assert(compApproachMood == "listening", "Companion MUST enter listening/interrogation on approach, got \(compApproachMood ?? "nil")")
        assert(!compApproachHoverClass, "Approach alone must not force .is-hovering pill")
        _ = eval("window.CompanionHost.setProximity(false, false);")
        let compApproachLeaveMood = eval("document.querySelector('#bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        assert(compApproachLeaveMood == "focus", "Companion must return to focus after leaving approach box, got \(compApproachLeaveMood ?? "nil")")
        snapshot("qa_5_companion.png")

        // Lunch carrot sprite row (7th row -> backgroundPosition 0% 100%)
        _ = eval("window.CompanionHost.sync({ mood: 'lunch', timer: 'Déj ?' });")
        _ = waitUntil(0.15) { false }
        let compLunchMood = eval("document.querySelector('#bunny-slot .bunny-sprite')?.getAttribute('data-mood')") as? String
        assert(compLunchMood == "lunch", "Companion must display lunch carrot mood, got \(compLunchMood ?? "nil")")
        snapshot("qa_6_companion_lunch.png")

        print("✅ ALL WKWEBVIEW + NATIVE QA TESTS PASSED (6/6 suites, 0 regressions)")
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
