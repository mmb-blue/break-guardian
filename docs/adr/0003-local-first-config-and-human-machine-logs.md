# 0003 — Local-First Config and Human + Machine Logs

## Context

Users run different music apps (Apple Music, Spotify, `ytm-rs`, Tidal) and different note/knowledge systems (Obsidian, Logseq, plain Markdown, Notion). Embedding third-party OAuth tokens or personal vault paths in the repository would compromise privacy and fail out of the box.

## Decision

- Store user preferences in `~/.config/break-guardian/config.json` with neutral defaults (`com.apple.Music`, daily logs off unless configured) and an interactive `--setup` CLI wizard.
- Emit a single column-aligned English event timeline (`~/.break-guardian/events.log`) with explicit timezone offsets (`Calendar.autoupdatingCurrent`), preserving user-entered intents and notes verbatim.
- Support `obsidian`, `markdown`, `jsonl` (for Notion/Shortcuts/scripts), and `none` for daily session logs.
