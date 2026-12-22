# 0001 — Swift AppKit + WKWebView over Electron or Tauri

## Context

Break Guardian needs to live continuously in the macOS menu bar / notch bezel (`NSPanel` above all Spaces and full-screen windows), inspect CoreAudio microphone/output status, and stay lightweight in RAM so users never feel tempted to quit it during heavy work sessions.

## Decision

Use a minimal Swift + AppKit + native `WKWebView` shell (`macos/`) wrapping a dependency-free web UI (`ui/`).

## Considered Options

- **Electron / Chromium**: rejected. High baseline memory footprint (~150–300 MB) and heavy bundle size for a persistent notch pill.
- **Tauri + Rust**: rejected. Requires a full Rust toolchain and Cargo dependency tree for contributors to build locally, whereas macOS ships `swift` and WebKit natively.
- **Pure SwiftUI**: rejected for the animated UI layer. Web CSS/SVG/Canvas makes fluid NotchNook curves, pastel aura meshes, film grain, and sprite animations faster to iterate and trivially previewable in any browser.
