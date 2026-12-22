# Architecture Overview

Break Guardian splits cleanly into two layers: a **portable Web UI** (`ui/`) and a **minimal native macOS shell** (`macos/`).

```mermaid
flowchart LR
    subgraph UI["ui/ (Portable HTML / CSS / JS)"]
        Index["index.html + app.js<br/>State machine & timers"]
        Bunny["bunny.js<br/>3x7 sprite & burrow"]
        CompUI["companion.html<br/>Detached corner view"]
    end

    subgraph Native["macos/ (Swift + AppKit + WKWebView)"]
        Island["IslandPanel.swift<br/>Notch NSPanel, hover, sleep/wake"]
        CompWin["CompanionPanel.swift<br/>Floating NSPanel"]
        Bridge["SystemBridge.swift<br/>CoreAudio, MediaRemote, FS"]
        Logger["EventLogger.swift<br/>Aligned events.log + JSONL"]
        Config["Config.swift<br/>~/.config/break-guardian/config.json"]
    end

    Index <-->|"WKScriptMessageHandler ('guardian')\nBreakGuardianHost.*"| Island
    CompUI <-->|"WKScriptMessageHandler ('companion')\nCompanionHost.*"| CompWin
    Island --> CompWin
    Island --> Bridge
    Island --> Logger
    Bridge --> Config
    Bridge --> Logger
```

---

## Layer Responsibilities

### 1. Portable UI (`ui/`)
- **Zero macOS dependencies:** Opening `ui/index.html` directly in any browser works for layout/state inspection.
- **State machine (`ui/app.js`):** Drives `sleep` → `focus` → `stretch` (`-5 min`) → `overtime` (`+Xm`) → `interstitial` → `pause` / `sleep`, plus `away` and `lunch`.
- **Sprite engine (`ui/bunny.js`):** Uses a `3×7` sprite sheet (`ui/assets/bunny-sprites.png`) with calm, non-chained organic micro-movements for persistent states and energetic intervals for `pause_ready`, `happy`, and `drink`.
- **Burrow state:** When `state.companionOut` is `true`, the notch pill and expanded card switch to `ui/assets/burrow.png` while `companionSync` keeps the detached corner window aligned with the active mode (ignoring notch hover proximity).

### 2. Native macOS Shell (`macos/`)
- **`IslandWindowController` (`macos/IslandPanel.swift`):**
  - Anchors an `NSPanel` flush to `screen.frame.maxY` on the selected display.
  - Drives proximity ear-perk (`listening`) and dwell-to-expand without magnetic SVG distortion.
  - Requires cursor exit after collapse (`requireExitAfterCollapse`) so clicking an action button does not immediately re-open the dropdown.
  - Listens to `NSWorkspace.willSleepNotification` / `didWakeNotification` and shifts `blockStartMs` / `pauseStartMs` so Mac sleep never inflates focus time.
- **`CompanionWindowController` (`macos/CompanionPanel.swift`):**
  - Hosts `companion.html` in a draggable `.floating` panel, caches cold-start `sync` payloads until `didFinish`, and re-clamps on display disconnect.
- **`SystemBridge` (`macos/SystemBridge.swift`):**
  - **Microphone detection:** `CoreAudio` input stream check (`kAudioDevicePropertyDeviceIsRunningSomewhere`).
  - **Music playback:** `CoreAudio` output process check (macOS 14.2+) with `MediaRemote` fallback, plus cancellable generation-guarded volume fade (`landing_volume_ratio`).
  - **Idle detection:** `CGEventSource.secondsSinceLastEventType` across mouse moves, clicks, scroll, key presses, and modifier flags.
  - **Persistence:** Atomic `water_state.json` updates, newline-sanitized Markdown/JSONL daily logs, and `autoupdatingCurrent` calendar/timezone checks.
- **`EventLogger` (`macos/EventLogger.swift`):**
  - Serial, thread-safe append to `~/.break-guardian/events.log` (fixed-width English columns + automatic `2 MB` rotation) and optional JSONL mirror.
