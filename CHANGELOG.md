# Changelog

## v2.8.2 — 2026-12-29

### Fixed & Improved
- **60-minute auto-sleep for Free · Companion (`Libre · Compagnon`) mode:** After 60 minutes of continuous inactivity (or >= 60 min of macOS system sleep / stale restart snapshot), Free mode now closes silently back to `sleep` (`Zzz`) and tucks the fox away without logging an inflated multi-hour session. Protected whenever an active microphone (`CoreAudio`) or *Off-screen session* (`craftMode`) is enabled.
- **Clean desktop companion tuck on Sleep ("Passer en dodo" / "Dormir"):** Exiting Free mode directly to sleep now always tucks the desktop companion back into the notch instead of restoring a detached sleeping bunny on the desktop, while chaining a new focus block or starting a break still preserves the pre-Free detached companion state.
- **Prevent companion `WKWebView` freeze over long uptimes:** Deduplicated `companionSync` payloads in both JS (`ui/app.js`) and Swift (`macos/CompanionPanel.swift`), removed blocking `requestAnimationFrame` promises on routine background syncs, and trimmed `will-change: background-position` from `.fox-sprite`.

## v2.8.1 — 2026-12-26

### Fixed
- **Fixed stuck `[timer] [◉]` hover bar above desktop fox/bunny:** Removed WebKit CSS `.stage:hover` rules from `ui/companion.css` (which could stay permanently stuck after hovering or dragging a floating non-activating `NSPanel`) so the hover bar and corner reset button are driven exclusively by `.stage.is-hovering` via Swift's 50 ms `NSEvent.mouseLocation` tracker (scheduled on `.common` RunLoop mode with an immediate initial sync on show).

## v2.8.0 — 2026-12-26

### Added
- **Little Fox companion in `Free · Buddy` (`Libre · Compagnon`) mode:** Starting Free/Companion mode now automatically pops out an animated quadruped fox (`ui/assets/fox-sprites.png`, `3×10` sheet + dedicated `ui/fox.js` engine) onto your desktop while locking the mossy burrow (`burrow.png`) in the notch and card (never recalling a rabbit). Pre-Free detached companion state (`companionOut`) is remembered and restored cleanly on exit (*Finish* / *Go to sleep*).
- **Screen-share hide/show toggle:** Clicking the burrow in the expanded card (`#card-bunny-btn`) hides or re-shows the fox on the fly while Free mode keeps counting silently in the notch.
- **Naked desktop fox & hover-only bar:** The fox sits cleanly on your desktop (`88×88 px`, zero CSS hue/sepia filters, native `1.0` brightness) with no permanent pill above it; hovering reveals the compact `[timer] [◉]` bar without interrupting animations (100 px proximity `listening` disabled for the fox).
- **Direct fox interactions & Option-A hydration sync (`water_state.json`):** Click the fox to pet it (`pet`, `row 2`) or drag (`> 4 px`) to move it across monitors. Every `50 min` of active time, a silent pastel water bowl appears beside the fox (`water`, `row 3 col 0`, auto-dismissed after `10 min` if ignored); clicking the fox when the bowl is shown — or clicking `💧` in the notch/card — increments `+1` in `water_state.json` and plays the `~2.7 s` lapping callback (`drinking`).
- **Autonomous fox life, break progression & silent macOS idle sleep:** Living `chill` state (grounded breathing, blinks, grooming `row 8`, floor stretch `row 9`, spontaneous solo star play `row 5`), joyful play bow (`impatient`, `row 6`) at **`90 min`** → seated nodding + startle (`tired`, `row 7`) at **`115 min`**, silent curl-up sleep (`sleep`, `row 0`) via native `CGEventSource` after `≥ 5 min` of inactivity (zero modal, chrono never freezes, opt-out via *Off-screen session*, real `≥ 3 min` break resets `90/115 min` fatigue, `~0.5 s` wake on return), and sober blink-only `meeting` presence whenever `CoreAudio` detects an active microphone.

## v2.7.1 — 2026-12-25

### Improved
- **Automatic periodic & wake update checks:** Break Guardian now checks GitHub Releases silently at startup (`+5s` with a single `+60s` offline retry), every **6 hours** while running, and on Mac wake (`+8s` after lid open if the last check failed or is `>= 1h` old) — so MacBook users who rarely reboot still discover new versions automatically.
- **Visible, non-intrusive footer update pill (`↑ vX.Y.Z`):** When an update is available, a soft mint pill appears right beside `⚙️` in the card footer (zero popups, zero menu-bar noise); clicking it opens Settings straight to the 1-click install button.

## v2.7.0 — 2026-12-25 🎄

> *Happy Holidays & Joyeuses fêtes to everyone reading this — hope your bunny keeps you cozy company without ever interrupting your flow!* 🐇✨

### Added
- **Free / Companion mode (`Libre · Compagnon`, replaces `Custom`):** Open-ended count-up session (`00:00` → `1h25` in the notch pill, `1:25:00` in the card) with zero target countdown, zero stretch fade, zero alarms, and idle auto-pause disabled by default. The bunny alternates naturally between calm sitting, ear grooming (`row 9`), and occasional joyful running bursts in place (`row 4`), switches to sleepy nodding (`free_tired`, `row 7`) after 90 min without a break, and supports either **Go to sleep** (`Passer en dodo`) without logging or **Finish** (`J'ai fini`) into the wrap-up interstitial to log and chain/pause/sleep.
- **Post-hoc off-screen recovery (`J'étais hors ordi`):** Added an explicit *I was off-screen* button on the away recovery panel to keep full elapsed time since block start and enable Off-screen mode for the rest of the block.
- **Lunch dismiss for the day (`Pas de pause déj aujourd'hui`):** Added a 1-click button on the lunch prompt to dismiss lunch reminders for the rest of the day and return straight to the open launch card without cutting music or logging a fake lunch break.

### Fixed
- **Never unmute macOS or blast silent videos on phase alarms:** `SystemBridge` now reads both `output volume` and `output muted` together (`readOutputAudioState`) and checks CoreAudio for non-music active outputs (`isOtherAudioOutputRunning`). If the Mac is muted or at volume `0` (not faded by Break Guardian), alarms stay silent and never unmute macOS; if another app (e.g. a browser video) is actively outputting audio, chimes never crank system volume to `alarm_volume`.
- **Lunch prompt no longer hijacks open launch panels or runs past 14:00:** Both Swift (`IslandPanel`) and JS (`app.js`) now prevent `triggerLunch` from overwriting `panel-idle` while the card is expanded, and aligned `checkLunchPrompt()` cutoff to `14:00` (matching the `11:30–14:00` lunch window).
- **Pause exit sync & duration logging (`END_PAUSE`):** Clicking *Back to focus* (`btn-resume-focus`) or *Go to sleep* (`btn-pause-sleep`) during a break now sends `endPause` with elapsed duration to Swift so `events.log` and `Statut-Live.md` stay accurately synchronized.

## v2.6.8 — 2026-12-23

### Improved & Fixed
- **Clean `@2x` pastel bunny sprite sheet (`1152×3840`):** Replaced the dark-haloed sprite sheet with freshly composited transparent `@2x` artwork (soft pastel contours, zero dark fringe on light surfaces) and normalized scale/body-axis alignment across `focus`, `stretch`, `tired`, `overtime`, and `overtime_tired` frames to remove head-size and frame-to-frame position jumps.
- **Per-row & per-state CSS tint calibration:** Added row-aware filters across both the notch island (`ui/styles.css`) and floating companion (`ui/companion.css`) so `stretch` stays warm peach without blowing out on light backgrounds, `focus` (`row 2`/`9`) and `tired` (`row 2`/`7`) share seamless mint shading, `overtime_tired` (`row 8`/`7`/`9`/`2`) stays consistently warm cream, and `@keyframes bunnyStartle` animates smoothly without jarring vertical pops.

## v2.6.7 — 2026-12-23

### Fixed & Improved
- **90-minute tired bunny during overtime (`overtime_tired`):** Extended the 90-minute cumulative break threshold (`TIRED_THRESHOLD_SECONDS`) into `overtime`, introducing `overtime_tired` which stays in `overtime` and randomly alternates across sleepy (`row 7`), impatient foot-tapping (`row 8`), and normal (`row 9` / `row 2`) animations.
- **Cleaner notched pause timer:** Removed the `"P "` prefix on notched displays during break (`00:50` / `03:00 ✓`).
- **Updated README showcase & stage visuals:** Regenerated `docs/assets/stages/*`, `docs/assets/stages-showcase.png`, and `docs/assets/social-preview.png` from fresh `WKWebView` QA renders.

## v2.6.6 — 2026-12-23

### Improved & Fixed
- **Subtle phase tinting on bunny sprite:** Added calibrated CSS phase filters on `.bunny-sprite` across both the island and floating companion (`focus` subtle mint tint, `stretch` pre-landing warm peach matching row 3 on non-stretch frames including hover `listening`, `overtime` soft warm cream with reduced blue, and `pause`/`sleep` kept untouched), plus `data-row` tracking in `bunny.js` and phase syncing through `IslandPanel` / `CompanionPanel`.
- **MacBook hardware notch support & session resilience (`a3609b3`):** Wrapped the MacBook hardware notch with smooth wing layout, session persistence/restoration across app restarts, and expanded 10-row sprite animations (`bunny-sprites.png`).

## v2.6.5 — 2026-12-23

### Improved
- **Always-visible floating companion status pill:** Kept the detached bunny timer pill visible at all times while revealing the corner reset button smoothly on hover.

## v2.6.4 — 2026-12-23

### Fixed & Improved
- **Reliable background Play/Pause on macOS 27 (ad-hoc `.app` fix):** Replaced the blocked `MRMediaRemoteGetNowPlayingApplicationPID` read inside ad-hoc bundles with public `CoreAudio` session presence (`coreAudioMusicState`), plus a post-pause CoreAudio tail guard (`suppressCoreAudioUntilDrop`) so the button flips straight to **Play music** upon `00:00` landing and resumes `ytm-rs` silently in the background.
- **Cleaner French & English button/subtitle copy:** Renamed *"Démarrer le bloc"* / *"Start focus block"* to **`C'est parti`** / **`Start focus`**, and shortened `subOvertime` to **`Temps en plus (+{mmss})`** so it fits without ellipsis.

## v2.6.3 — 2026-12-23

### Fixed
- **Single-instance guard & cleaner auto-updater relaunch:** Added a bundle-level single-instance guard in `AppDelegate` so two Break Guardian islands can never stack on the notch, and removed `-n` from `AppUpdater`'s relaunch `/usr/bin/open`.
- **Zero window popup when music app is already running:** `playConfiguredOrWarmup` no longer calls `NSWorkspace.openApplication` if the configured player (`ytm-rs`) is already running, preventing macOS reopen (`rapp`) from raising the window in front of your workspace.

## v2.6.2 — 2026-12-23

### Improved
- **Clearer FR/EN microcopy:** Renamed `"Musique avec le bloc"` / `"Music with block"` to **`Avec musique`** / **`With music`**, and `"J'ai fini → Pause"` / `"Finish -> Break"` to **`J'ai fini`** / **`Finish block`** so chaining into another focus block from the wrap-up view feels obvious.

## v2.6.1 — 2026-12-23

### Fixed & Improved
- **Pure `Submarine` alarm on every alert (including `00:00` landing):** Removed `Purr` / `Glass` / `Hero` chimes in favor of pure **`Submarine`** across all alarms (`LANDING_REACHED` at `00:00`, `3 min` break milestone, and `"Still there?"`) with a louder dedicated alarm floor (`alarm_volume: 80`).
- **Silent background music handling (`ytm-rs`):** Changed `playConfiguredOrWarmup` to launch/wake third-party music apps with `activate: false` so pressing Play never pulls the `ytm-rs` window over your workspace (explicit `↗` button still opens it in front).
- **Smooth overtime resume state:** Immediately flips the live music control to *Play music* upon `00:00` landing pause so resuming music while finishing a task in overtime takes 1 click.

## v2.6.0 — 2026-12-23

### Added
- **Chain next focus block without a break:** Added **Next block (`Enchaîner un bloc`)** in the wrap-up view so you can save the finished session and jump straight into setting up the next focus block without forcing a pause or closing the notch.
- **Cross-screen detached bunny & pointer-accurate Swift drag:** Reworked detached companion dragging (`dragStart` / `dragMove` / `dragEnd` anchored via `NSEvent.mouseLocation` with `isMovableByWindowBackground = false`) so the bunny stays locked under your cursor and crosses freely onto a secondary monitor while keeping the notch island & burrow on the primary display.
- **1-click AI Agent connection & automatic Obsidian detection:** Simplified daily log settings (internal logs by default, automatic Obsidian handling for both `YYYY-MM-DD-Daily.md` and standard `YYYY-MM-DD.md` with auto-creation when missing, removed misleading Notion label) plus a **Connect AI Agent** button copying local config/log paths into the clipboard.

### Improved
- **Cold-start & pause music guard (no accidental Apple Music launch):** Both block start and pause Play/Pause now verify via `MediaRemote` / `CoreAudio` that the configured player owns `NowPlaying` before sending `kMRPlay`; third-party players like `ytm-rs` open smoothly with a gentle hint instead of triggering Apple Music.
- **Progressive fade to silence + decoupled alarm track (`Purr → Submarine`):** Stretch/landing now fades music progressively down to `0`, pauses playback cleanly, and restores system volume; alarms (`3 min` break chime & `"Still there?"`) ring at an independent audible level (`alarm_volume`) with **`Purr → Submarine`** (louder `Submarine`) and automatically resume pause music afterward if it was playing.
- **Cleaner event logs:** Kept `lang` and `tz` in `APP_START` and removed routine `lang=` noise from `CONFIG_SAVED` / `SETUP_SKIPPED`.

## v2.5.4 — 2026-12-22

### Improved
- **Gear update badge alignment:** Anchored the mint notification dot cleanly onto the top-right corner edge of the `⚙️` button box instead of sitting over the gear cog.
- **Cleaner detached bunny hover pill:** Kept the companion pill strictly focused on live timer/state (`Zzz` / `24:19` + `◉` corner reset) without misleading `"dock back"` / `"rentrer"` text, keeping `"Return to burrow"` as a light tooltip on the bunny itself.

## v2.5.3 — 2026-12-22

### Fixed & Added
- **Fixed detached bunny stuck in alert/listening pose:** `CompanionHost.setProximity(near, hovering)` now syncs `isHovering` cleanly and forces a proximity refresh right after dragging ends, so moving the bunny across the screen never locks its ears in the raised alert pose.
- **Snap-to-corner button (`◉`):** Added a concentric-circle button next to the companion hover pill (`dock back`) to snap a dragged desktop bunny back to its default bottom-right corner in one click.

## v2.5.2 — 2026-12-22

### Improved
- **Music picker copy:** Renamed the Finder browse button next to the Music dropdown from *"Choose…"* / *"Choisir…"* to *"+ Add…"* / *"+ Ajouter…"* so it no longer duplicates the dropdown action.
- **Quit button in Settings:** Added a clean **Quit / Quitter** button inside Settings (`⚙️`) so users can close Break Guardian cleanly from the UI without using Activity Monitor.
- **Update notification badge & draggable desktop bunny:** Refined the update badge dot on the `⚙️` Settings icon and fixed Pointer Events drag-and-drop directly on the detached desktop bunny (`Companion`) so dragging moves it across the screen while clicking docks it back into the burrow.

## v2.5.1 — 2026-12-22

### Security & Hardening
- **HTTP redirect pinning & anti-downgrade verification (`AppUpdater`):** Validates HTTP 302 redirect destinations against trusted GitHub hosts via `URLSessionTaskDelegate`, verifies extracted `Contents/Info.plist` bundle identifier and exact target version (`> currentVersion`), rejects pre-release tags, enforces exact `SHA256SUMS.txt` filename uniqueness, checks against escaping symlinks inside extracted updates, creates `0o700` staging directories, restricts in-place updates strictly to `/Applications/` or `~/Applications/`, and detaches helper stdio cleanly with fallback exit checks.
- **Symlink & path guardrails:** Added `!isSymlink` + atomic writes to `markdown`/`obsidian` daily session logs, re-validated `openEventLog` destinations (`log`/`txt`, non-symlink), blocked `~/.zshenv`, `~/.profile`, and `~/Library/Launch*` in `Config.isSafeDestination`, and strictly validated semver strings in `scripts/package_app.sh`.
- **README downloads badge:** Added live GitHub Releases download counter badge in `README.md`.

## v2.5.0 — 2026-12-22

### Added
- **In-app 1-click updates (no re-download / no Gatekeeper drag-and-drop):** Silently checks GitHub Releases and adds an **Updates** row inside Settings (`⚙️`) that downloads, verifies the `SHA256SUMS.txt` digest via `CryptoKit`, verifies the bundle & `--doctor`, swaps the app cleanly (with automatic `~/Applications` fallback if `/Applications` blocks terminal/helper writes), and relaunches without browser quarantine.
- **Persistent Settings & dirty-state Save guard:** The Settings panel stays open until explicitly cancelled or saved, and dims/disables **Save** whenever no setting has changed.

### Changed
- **Real cogwheel gear icon & decoupled footer:** Replaced the spoked sun-like icon with a crisp notched gear cogwheel and removed the `"Main"` / `"Display 2"` text from the bottom-right footer, moving the compact `1/2` screen badge up next to the top-right screen switcher.

## v2.4.0 — 2026-12-22

### Added
- **In-App First-Launch Setup Wizard & Bottom-Right Settings (`⚙️`):** Brand-new installs (no `config.json` yet) open straight into a guided 1-screen setup card; the bottom-right footer gear icon opens Settings anytime later without leaving the notch.
- **Native Language, Music Player & Log Destination Pickers:** Switch live between English and Français, auto-detect installed players (Spotify, Apple Music, `ytm-rs`, YouTube Music, Tidal, Deezer, VLC) or browse any `.app`, choose daily log format (`Timeline only`, `Markdown folder`, `Obsidian Daily`, `JSONL`) via native macOS folder picker, and open `~/.break-guardian/events.log` in 1 click.

### Fixed
- **No unsolicited Apple Music launch on fresh installs:** New installs now default music integration to `None (disabled)` and daily logs to `Timeline only` (`events.log`) until configured, hiding empty music controls instead of launching Apple Music by surprise.
- **Single-display cleanup:** The top-right display switcher button and footer screen badge automatically hide when only one screen is connected (`NSScreen.screens.count <= 1`) and appear dynamically when a secondary display is attached.

## v2.3.4 — 2026-12-22

### Fixed
- **Crash on standalone `.app` launch (`fatalError: unable to find bundle named BreakGuardian_BreakGuardian`):** Added `LocalWebViewGuard.uiDirectoryURL()` resolving UI resources from `Contents/Resources/` (`BreakGuardian_BreakGuardian.bundle` and direct `Contents/Resources/ui`) before touching SwiftPM's `Bundle.module` accessor, and verified isolated `.app` launch in `--doctor` & `scripts/package_app.sh`.

## v2.3.3 — 2026-12-22

### Changed
- **Minimal Off-screen toggle:** Replaced the heavy segmented `At Mac / Off-screen (Craft)` box with a quiet native toggle (`Session hors ordi` / `Off-screen session`) matching `Music with block`, applicable to reading, journaling, sketching, or any away-from-Mac focus work.

## v2.3.2 — 2026-12-22

### Added
- **At Mac vs. Off-screen (Craft) selector on block start:** Choose **`At Mac` / `Sur ordi`** (idle check active) or **`Off-screen (Craft)` / `Hors ordi (Craft)`** before starting a focus block so sketching, journaling, or reading never gets interrupted by idle prompts.
- **Auto-open welcome card on first launch & icon reopen:** Brand-new users (`no events.log yet`) or clicking `BreakGuardian.app` while running immediately drop down the notch card instead of hiding silently in the notch pill.
- **In-DMG Gatekeeper instructions & zero-quarantine 1-line install:** Added `If macOS blocks app - READ ME.txt` inside `.dmg` and a clean `curl` + `ditto` quick-install in `README.md`.

### Fixed
- **Pause music before ringing chimes:** Both `PAUSE_3M_CHIME` and `STILL_THERE_PROMPT` now pause active playback (`kMRPause`) and wait `0.3s` before playing the two-wave chime (`Glass` + `Hero` x2) so music never drowns out the alert; answering **"Yes, still here"** or **"Switch to Off-screen"** resumes music automatically (`kMRPlay`).

## v2.3.1 — 2026-12-22

### Added
- **Netflix-style "Still there?" craft check-in:** After `idle_pause_seconds` (`300s`), Break Guardian displays a gentle 60-second countdown prompt (`still_there_countdown_seconds`) with **Yes, still here**, **Craft mode (this block)** (disables idle pauses for off-screen crafting/journaling until the block ends), and **Pause**.
- **Bilingual UI & CLI setup (`EN` / `FR`):** Configurable `language` key (`en` default, `fr` supported across pill, cards, detached companion, and `--doctor`).
- **Full macOS Edit shortcuts:** `Cmd+A`, `Cmd+C`, `Cmd+X`, `Cmd+V`, `Cmd+Z` / `Shift+Cmd+Z` enabled inside notch inputs.
- **Universal `.app` release packaging (`scripts/package_app.sh`):** Packages a ready-to-run Universal (`arm64` + `x86_64`) `BreakGuardian.app` bundle for GitHub Releases.

### Improved
- **Pause & check-in chimes:** Upgraded the `3 min` pause chime to a calmer two-wave chime (`Glass` + `Hero` x2) on the active output and added a soft check-in chime when *"Still there?"* appears.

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
