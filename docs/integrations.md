# Integrations & Configuration Guide

Break Guardian stores its configuration as a plain, human- and machine-readable JSON file at:

- `~/.config/break-guardian/config.json` *(primary)*
- `~/Library/Application Support/BreakGuardian/config.json` *(fallback)*

Run `.build/release/BreakGuardian --setup` to generate it interactively, or edit it directly. Partial configs are supported—any omitted field falls back to its built-in default.

---

## 1. Music App Integration

Break Guardian detects playback via CoreAudio (`macOS 14.2+`) / `MediaRemote` and launches or targets your preferred app using its macOS bundle identifier:

| App | `music_app_name` | `music_app_bundle_id` |
| :--- | :--- | :--- |
| **Apple Music** *(default)* | `"Music"` | `"com.apple.Music"` |
| **Spotify** | `"Spotify"` | `"com.spotify.client"` |
| **YouTube Music (`ytm-rs`)** | `"ytm-rs"` | `"io.github.grapedjuice.ytm-rs"` |
| **Tidal** | `"Tidal"` | `"com.tidal.desktop"` |
| **Disable music button** | `""` | `""` |

> [!TIP]
> Find any installed macOS app's bundle ID in Terminal:
> ```bash
> osascript -e 'id of app "Spotify"'
> ```

---

## 2. Daily Session Log Destinations

Set `daily_log_format` and `obsidian_daily_dir` in `config.json`:

### A. Obsidian Daily Notes (`"daily_log_format": "obsidian"`)
Appends finished focus blocks to `<obsidian_daily_dir>/YYYY-MM-DD-Daily.md` under `### 🐇 Sessions Focus (Break Guardian)`:

```json
{
  "daily_log_format": "obsidian",
  "obsidian_daily_dir": "~/Documents/Obsidian/Daily",
  "obsidian_live_file": "~/Documents/Obsidian/BreakGuardian-Live.md"
}
```
If `obsidian_live_file` is set (and its parent directory exists), Break Guardian writes a live Markdown callout reflecting your active state and hydration count.

### B. Plain Markdown Folder (`"daily_log_format": "markdown"`)
Creates or appends to `<obsidian_daily_dir>/YYYY-MM-DD.md` (ideal for Logseq, Foam, iA Writer, or plain text folders):

```json
{
  "daily_log_format": "markdown",
  "obsidian_daily_dir": "~/Documents/BreakGuardian-Logs"
}
```

### C. Machine-Readable JSONL for Notion / Shortcuts / Scripts (`"daily_log_format": "jsonl"`)
Appends one JSON line per logged session to `<obsidian_daily_dir>/sessions.jsonl` (or directly to that path if it ends with `.jsonl`):

```json
{
  "daily_log_format": "jsonl",
  "obsidian_daily_dir": "~/.break-guardian/sessions.jsonl"
}
```

Example output line:
```json
{"minutes":50,"note":"Drafting ADR docs","timestamp":"2026-12-22T20:55:18+01:00","timezone":"Europe/Paris"}
```
You can watch `sessions.jsonl` with a local script, Apple Shortcut, or cron job to push completed blocks straight into a **Notion database** via the Notion API without coupling API keys into Break Guardian.

### D. Event Timeline Only (`"daily_log_format": "none"`)
Disables daily note writes while keeping `~/.break-guardian/events.log` active.

---

## 3. Event Timeline Log (`events.log`) & Timezones

Every user trigger (`USER`), timer milestone (`AUTO`), and system signal (`SYSTEM`) is written to `event_log_file` (default `~/.break-guardian/events.log`):

```text
TIMESTAMP                 | SOURCE | EVENT               | MODE       | DETAILS
2026-12-22 20:55:18 +0100 | SYSTEM | APP_START           | sleep      | tz=Europe/Paris | music=Music | daily_log=obsidian
```

- **Timezones:** Break Guardian uses macOS `Calendar.autoupdatingCurrent` and `TimeZone.autoupdatingCurrent`, so timestamps, daily file rollovers, and the `11:30–14:00` lunch window automatically adapt if you change timezones.
- **Machine mirror:** Set `"event_jsonl_file": "~/.break-guardian/events.jsonl"` to mirror every event row as JSON.
- **Read in Terminal:** `.build/release/BreakGuardian --logs 50`

---

## 4. LaunchAgent Auto-Start

To launch Break Guardian automatically at login, save `~/Library/LaunchAgents/com.breakguardian.app.plist` (replace `<PATH_TO_REPO>` and `<USER>`):

```xml
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>com.breakguardian.app</string>
    <key>ProgramArguments</key>
    <array>
        <string><PATH_TO_REPO>/.build/release/BreakGuardian</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
    <key>KeepAlive</key>
    <true/>
    <key>StandardOutPath</key>
    <string>/Users/<USER>/.break-guardian/guardian.log</string>
    <key>StandardErrorPath</key>
    <string>/Users/<USER>/.break-guardian/guardian.log</string>
    <key>ProcessType</key>
    <string>Interactive</string>
</dict>
</plist>
```

Load it with:
```bash
launchctl bootstrap "gui/$(id -u)" ~/Library/LaunchAgents/com.breakguardian.app.plist
```
