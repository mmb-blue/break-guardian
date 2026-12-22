# Changelog

## v2.3.0 — 2026-12-22

### Added
- **Burrow (`terrier`) mode in notch island:** Replaced the ghost rabbit silhouette with transparent burrow artwork (`ui/assets/burrow.png`) in both the collapsed pill and expanded card when the companion is popped out; clicking the burrow recalls the rabbit.
- **Column-aligned English event timeline (`EventLogger`):** Logs user actions, automatic timer signals, and system events (sleep/wake, mic state) to `~/.break-guardian/events.log` with optional JSONL mirroring, preserving user-entered notes verbatim.
- **Interactive CLI (`--setup`, `--logs`, `--doctor`, `--help`):** Guided terminal wizard for connecting any macOS music player and choosing Obsidian, plain Markdown, JSONL (Notion/automation-ready), or local-only logs.
- **Automatic timezone adaptation:** Switched calendar/date helpers to `Calendar.autoupdatingCurrent` and `TimeZone.autoupdatingCurrent`.
- **Open-source documentation & stage showcase:** Added `README.md`, `docs/architecture.md`, `docs/integrations.md`, `docs/adr/`, `CONTRIBUTING.md`, `LICENSE`, `.github/workflows/qa.yml`, and stage screenshots.

### Fixed
- Retained `AppDelegate` strongly in `BreakGuardianMain` to avoid early ARC deallocation under release `-O`.
- Fixed `WKScriptMessageHandler` retain cycles in `IslandWindowController` and `CompanionWindowController`, added `webViewWebContentProcessDidTerminate` recovery, and removed `NSEvent`/observer leaks.
- Synchronized volume ducking/restoration with `NSLock` + generation-checked `DispatchWorkItem`s and wired `config.landingVolumeRatio`.
- Dispatched `checkIsMediaPlaying` callbacks onto the main thread.
- Added Mac sleep/wake (`willSleepNotification` / `didWakeNotification`) elapsed-time adjustment and expanded `idleSeconds()` to include clicks, scroll wheel, and modifier keys.
- Prevented hover-collapse from dismissing `away` / `interstitial` recovery panels, prevented immediate re-open after click-collapse, stopped detached companion clicks from collapsing the island, and stopped notch hover from waking the detached companion.
- Fixed `enterLanding` being skipped after `enterStretch`, fixed `away` resume crediting idle duration, validated custom timer inputs against `NaN`, guarded double-clicks on session logging, and sanitized newlines in Markdown logs.
