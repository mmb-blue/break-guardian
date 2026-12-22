#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
SNAP_DIR="${1:-$ROOT_DIR/tests/snapshots}"

echo "1/4 JS syntax check..."
node --check "$ROOT_DIR/ui/i18n.js"
node --check "$ROOT_DIR/ui/bunny.js"
node --check "$ROOT_DIR/ui/app.js"
node --check "$ROOT_DIR/ui/companion.js"

echo "2/4 JS unit checks (3-min chime milestone + liquid math)..."
node --test "$ROOT_DIR/tests/ui_logic.test.mjs"

echo "3/4 Swift release build..."
swift build --package-path "$ROOT_DIR" -c release

echo "4/4 Real WKWebView E2E & Geometry QA..."
BIN="/tmp/break_guardian_qa_runner"
swiftc -O "$ROOT_DIR/tests/qa_ui_runner.swift" -framework AppKit -framework WebKit -o "$BIN"
"$BIN" "$ROOT_DIR" "$SNAP_DIR"
rm -f "$BIN"

echo "5/5 CLI & fresh-install defaults smoke check (--help & --doctor)..."
"$ROOT_DIR/.build/release/BreakGuardian" --help >/dev/null
"$ROOT_DIR/.build/release/BreakGuardian" --doctor >/dev/null
FRESH_HOME="$(mktemp -d /tmp/bg_fresh_home.XXXXXX)"
trap 'rm -rf "$FRESH_HOME"' EXIT
FRESH_DOC="$(HOME="$FRESH_HOME" "$ROOT_DIR/.build/release/BreakGuardian" --doctor)"
echo "$FRESH_DOC" | grep -q "Music app        : (none) -> disabled" || { echo "❌ Fresh install must NOT enable Apple Music by default" >&2; exit 1; }
echo "$FRESH_DOC" | grep -q "Daily log format : none" || { echo "❌ Fresh install daily log format must default to none" >&2; exit 1; }
echo "✅ CLI & fresh-install defaults smoke check passed"
