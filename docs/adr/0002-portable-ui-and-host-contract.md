# 0002 — Portable UI and Strict Host Contract

## Context

Keeping `ui/` decoupled from macOS system APIs allows contributors to test layout, state transitions, and animations in a regular browser or headless `node --test` VM without needing Xcode or mocked AppKit windows.

## Decision

`ui/app.js` communicates with `macos/` exclusively through `window.webkit.messageHandlers.guardian.postMessage(...)` (guarded by `isNative`) and receives native events exclusively via `window.BreakGuardianHost`. `ui/companion.html` mirrors this contract via `companion` and `window.CompanionHost`.

## Consequences

- `ui/` can be ported to Linux/Windows shells (Tauri, GTK WebKit, Electron) without rewriting timer logic, sprites, or views.
- Every UI state transition can be unit-tested in Node (`tests/ui_logic.test.mjs`) and E2E-tested in a real headless `WKWebView` (`tests/qa_ui_runner.swift`).
