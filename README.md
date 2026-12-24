# 🐇 Break Guardian

A calm, ADHD-friendly **Always-on-Top focus & break companion** for macOS, built around an animated 2D rabbit living beneath your MacBook notch (or top-center menu bar) with a detachable corner companion and burrow mode.

![macOS 13+](https://img.shields.io/badge/macOS-13%2B-000000?style=flat-square&logo=apple)
![Swift 5.9+](https://img.shields.io/badge/Swift-5.9%2B-F05138?style=flat-square&logo=swift&logoColor=white)
![Zero Runtime Dependencies](https://img.shields.io/badge/Dependencies-Zero-22c55e?style=flat-square)
![GitHub Downloads](https://img.shields.io/github/downloads/mmb-blue/break-guardian/total?style=flat-square&label=Downloads&color=22c55e)
![License: MIT](https://img.shields.io/badge/License-MIT-blue?style=flat-square)

![Break Guardian States Showcase](docs/assets/stages-showcase.png)

---

## ✨ Why Break Guardian?

Traditional Pomodoro apps fight hyperfocus with hard screen locks and jarring alarms. **Break Guardian** respects your flow:

- **Notch-anchored, zero clutter:** Lives quietly as a compact pill at the top of your primary (or secondary) screen, expanding smoothly on hover/click and collapsing when you move away.
- **Gentle landing instead of hard cutoffs:** Optional `-5 min` stretch pre-signal gently fades music volume, then transitions into an open-ended **Landing (`+Xm`)** counter so you can finish your thought cleanly.
- **Meeting-aware (`CoreAudio`):** Detects active microphone input and never interrupts calls with break chimes or away freezes.
- **Auto-freeze on absence:** If you step away for `5 min` (configurable) without mic activity, your block freezes at your actual departure time and offers *Save → Pause*, *Resume*, or *Cancel*.
- **Detachable companion + burrow:** Click the rabbit in the card to pop it out onto your desktop corner; a mossy **burrow** remains in the notch island (click it anytime to call the rabbit back).
- **Hydration & lunch awareness:** 1-click water glass counter (`water_state.json`) + non-intrusive `11:30–14:00` lunch break option.
- **Column-aligned audit logs & local-first integrations:** Human-readable event timeline (`events.log`), optional JSONL stream, and flexible daily logging (`Obsidian`, plain `Markdown`, `JSONL` for Notion/automations, or disabled).

---

## 🖼️ States at a Glance

| Stage | Preview | What happens |
| :--- | :---: | :--- |
| **Notch Wake & Burrow Pill** | ![Wake Pill](docs/assets/stages/01-wake-pill.png) ![Burrow Pill](docs/assets/stages/05-burrow-pill.png) | Ears perk up as the cursor approaches the notch; shows the burrow when the bunny is popped out. |
| **Idle & Presets** | ![Idle Card](docs/assets/stages/02-idle-card.png) | `25m`, `50m`, `Free / Buddy` (open-ended companion mode, zero alarms), or free `Pause`, plus optional block intent & music toggle. |
| **Focus & Landing** | ![Focus Card](docs/assets/stages/03-focus-card.png) | Live countdown, progress bar, quick music Play/Pause, screen switcher (`🖥️`), and `Finish → Pause`. |
| **Pause & Burrow** | ![Pause Card](docs/assets/stages/04-pause-burrow-card.png) | Count-up break timer with soft 2-note chime (`Glass` + `Hero`) at `3 min` and detachable companion. |
| **Away Recovery** | ![Away Card](docs/assets/stages/06-away-recovery.png) | Automatically freezes focus when idle (`>= 300s`), subtracting absence time on resume. |
| **Lunch Prompt & Companion** | ![Lunch prompt dialog](docs/assets/stages/07-lunch-prompt.png) ![Detachable corner companion](docs/assets/stages/08-companion-focus.png) | Gentle weekday `13:00` lunch check and draggable corner companion synced with the active mode. |

---

## 🚀 Quick Start (macOS 13+)

### Option 1 — Quick Terminal Install (No Gatekeeper Warning + In-App Auto-Updates, Recommended)
Files downloaded from a browser get tagged by macOS Gatekeeper until an indie app pays Apple's $99/yr notarization fee. Installing via `curl` into `~/Applications` avoids browser quarantine completely **and** lets future updates run in 1 click directly from inside **⚙️ Settings**:

```bash
mkdir -p ~/Applications \
  && curl -fsSL https://github.com/mmb-blue/break-guardian/releases/latest/download/BreakGuardian-macOS-universal.zip -o /tmp/BreakGuardian.zip \
  && rm -rf ~/Applications/BreakGuardian.app \
  && ditto -x -k /tmp/BreakGuardian.zip ~/Applications \
  && rm -f /tmp/BreakGuardian.zip \
  && open ~/Applications/BreakGuardian.app
```

### Option 2 — Download the `.dmg` Installer
1. Download **`BreakGuardian-macOS-universal.dmg`** from the [**Latest Release**](https://github.com/mmb-blue/break-guardian/releases/latest) (Universal binary for Apple Silicon & Intel Macs).
2. Open the `.dmg` and **drag `BreakGuardian.app` into `Applications` first** *(do not launch from inside the read-only `.dmg` or Privacy & Security will fail to authorize it)*.
3. **If macOS shows "Apple could not verify BreakGuardian.app" / "Move to Trash":** Click **Done** (not Move to Trash), then either clear browser quarantine once:
   ```bash
   xattr -dr com.apple.quarantine /Applications/BreakGuardian.app && open /Applications/BreakGuardian.app
   ```
   *(Or go to System Settings → Privacy & Security → **Open Anyway** after copying to `/Applications`.)*

*(Optional, 30s)* Customize language (`EN`/`FR`), music player (`Spotify`, `ytm-rs`, `Apple Music`), or Obsidian/Markdown/JSONL logs:
```bash
/Applications/BreakGuardian.app/Contents/MacOS/BreakGuardian --setup
```

### Option 3 — Build from Source
```bash
git clone https://github.com/mmb-blue/break-guardian.git
cd break-guardian
swift build -c release
```

Run the interactive setup wizard (`EN`/`FR`, music app, daily log target) and health check:

```bash
.build/release/BreakGuardian --setup
.build/release/BreakGuardian --doctor
.build/release/BreakGuardian
```

To keep it running automatically on login via `launchd`, see [docs/integrations.md](docs/integrations.md#4-launchagent-auto-start).

> **Note — MacBook Notch & Menu Bar Space:** On MacBooks with a hardware notch, Break Guardian wraps directly around the notch (`32 px` left wing for the bunny, `52 px` right wing for the timer). Because macOS provides a fixed width between app menus and the notch, keeping many third-party status icons open simultaneously can cause icons near the notch to collide with the pill or get clipped on narrow screens. Trim unused menu bar icons in **System Settings → Menu Bar** (or group them with a menu bar manager like *Ice* / *Hidden Bar*), or right-click the pill to move it to an external display.

---

## 🧰 CLI Commands

| Command | Purpose |
| :--- | :--- |
| `BreakGuardian` | Launch the notch & companion UI |
| `BreakGuardian --setup` | Interactive wizard writing `~/.config/break-guardian/config.json` |
| `BreakGuardian --logs [N]` | Print the last `N` aligned rows from `~/.break-guardian/events.log` (default: `40`) |
| `BreakGuardian --doctor` | Inspect active config path, timezone, music app availability, and log targets |
| `BreakGuardian --help` | Display CLI usage |

### Example `events.log` Output
All system/auto events are logged in aligned English columns with local timezone (`Calendar.autoupdatingCurrent`), while user-entered intents and notes remain verbatim:

```text
TIMESTAMP                 | SOURCE | EVENT               | MODE       | DETAILS
2026-12-22 20:55:18 +0100 | SYSTEM | APP_START           | sleep      | tz=Europe/Paris | music=Music | daily_log=obsidian
2026-12-22 20:55:30 +0100 | USER   | START_FOCUS         | focus      | target=50m | music=on | intent="Design system audit"
2026-12-22 21:40:30 +0100 | AUTO   | STRETCH_SIGNAL      | stretch    | remaining<=5m | duck_ratio=0.55
2026-12-22 21:45:30 +0100 | AUTO   | LANDING_REACHED     | overtime   | target_elapsed=50m
2026-12-22 21:46:12 +0100 | USER   | SESSION_LOGGED      | interstit  | duration=51m | format=obsidian | note="Audited tokens & variants"
```

---

## ⚙️ Configuration Reference

Config is read from `~/.config/break-guardian/config.json` (fallback: `~/Library/Application Support/BreakGuardian/config.json`). See [config.example.json](config.example.json) and [docs/integrations.md](docs/integrations.md) for full details on **Music**, **Obsidian**, **Markdown**, **JSONL / Notion**, and **Timezone** handling.

---

## 🏗️ Architecture & Documentation

```text
break-guardian/
├── Package.swift                 # SwiftPM package (macOS 13+, zero external packages)
├── config.example.json           # Annotated template config
├── macos/                        # Native AppKit + WKWebView shell
│   ├── App.swift                 # Entrypoint + CLI dispatch
│   ├── CliCommands.swift         # --setup, --logs, --doctor, --help
│   ├── Config.swift              # Resilient partial-JSON config loader
│   ├── EventLogger.swift         # Column-aligned + optional JSONL logger
│   ├── SystemBridge.swift        # CoreAudio mic/output, MediaRemote, osascript volume, FS sync
│   ├── IslandPanel.swift         # Notch NSPanel, hover/proximity, sleep/wake, JS bridge
│   └── CompanionPanel.swift      # Floating corner bunny NSPanel
├── ui/                           # 100% portable HTML / CSS / JS / PNG assets (no macOS deps)
│   ├── index.html & companion.html
│   ├── app.js, bunny.js, companion.js & i18n.js
│   ├── styles.css & companion.css
│   └── assets/                   # 3x7 bunny sprite sheet, burrow artwork & SVG icon
├── tests/                        # Unit tests (node --test) + real WKWebView E2E runner
│   ├── run_qa.sh
│   ├── ui_logic.test.mjs
│   └── qa_ui_runner.swift
└── docs/                         # Architecture, integrations, ADRs, and stage screenshots
```

- [docs/architecture.md](docs/architecture.md) — Native shell vs. portable UI bridge and state machine
- [docs/integrations.md](docs/integrations.md) — Music players, Obsidian, Markdown, Notion/JSONL, and LaunchAgent
- [docs/adr/](docs/adr/) — Architecture Decision Records (`0001`–`0003`)
- [CONTRIBUTING.md](CONTRIBUTING.md) & [CHANGELOG.md](CHANGELOG.md)

---

## 🧪 Running the QA Suite

```bash
./tests/run_qa.sh
```

Runs 5 checks in sequence:
1. JS syntax checks (`node --check`)
2. JS unit tests (`node --test tests/ui_logic.test.mjs`)
3. Swift release build (`swift build -c release`)
4. Real headless `WKWebView` E2E & geometry assertions (`tests/qa_ui_runner.swift`)
5. CLI smoke tests (`--help` and `--doctor`)

---

## 📄 License

MIT — see [LICENSE](LICENSE).
