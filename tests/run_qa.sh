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
echo "6/6 AppUpdater semver, SHA-256 & URL allowlist checks..."
UPD_BIN="/tmp/bg_updater_qa"
UPD_SRC="/tmp/bg_updater_qa.swift"
cat > "$UPD_SRC" <<'SWIFT'
import Foundation
@main
enum UpdaterQA {
    static func main() throws {
        precondition(AppUpdater.normalizeVersion("v2.5.0") == "2.5.0")
        precondition(AppUpdater.normalizeVersion("v2.6.0-rc.1") == "")
        precondition(AppUpdater.isVersionNewer("2.5.1", than: "2.5.0") == true)
        precondition(AppUpdater.isVersionNewer("2.6.0", than: "2.5.9") == true)
        precondition(AppUpdater.isVersionNewer("2.5.0", than: "2.5.0") == false)
        precondition(AppUpdater.isVersionNewer("2.4.9", than: "2.5.0") == false)
        precondition(AppUpdater.isTrustedGitHubURL(URL(string: "https://github.com/mmb-blue/break-guardian/releases/latest")) == true)
        precondition(AppUpdater.isTrustedGitHubURL(URL(string: "https://objects.githubusercontent.com/file.zip")) == true)
        precondition(AppUpdater.isTrustedGitHubURL(URL(string: "https://release-assets.githubusercontent.com/file.zip")) == true)
        precondition(AppUpdater.isTrustedGitHubURL(URL(string: "http://github.com/evil.zip")) == false)
        precondition(AppUpdater.isTrustedGitHubURL(URL(string: "https://evil.example.com/BreakGuardian.zip")) == false)
        precondition(AppUpdater.isInstalledApplicationsBundle(URL(fileURLWithPath: "/Applications/BreakGuardian.app")) == true)
        let userApps = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Applications/BreakGuardian.app")
        precondition(AppUpdater.isInstalledApplicationsBundle(userApps) == true)
        precondition(AppUpdater.isInstalledApplicationsBundle(URL(fileURLWithPath: "/Users/someone/Downloads/Applications/BreakGuardian.app")) == false)
        precondition(AppUpdater.isInstalledApplicationsBundle(URL(fileURLWithPath: "/Volumes/BreakGuardian/BreakGuardian.app")) == false)
        let sums = """
        f167b4f9b3c8938be1cb57efbca0dca8c5b275fadcc13b4b4711bf05f637995c  BreakGuardian-macOS-universal.zip
        aaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaaa  nested/Other.zip
        """
        precondition(AppUpdater.parseExpectedSHA256(from: sums, assetName: "BreakGuardian-macOS-universal.zip") == "f167b4f9b3c8938be1cb57efbca0dca8c5b275fadcc13b4b4711bf05f637995c")
        precondition(AppUpdater.parseExpectedSHA256(from: sums, assetName: "Other.zip") == nil)
        let conflictSums = """
        f167b4f9b3c8938be1cb57efbca0dca8c5b275fadcc13b4b4711bf05f637995c  BreakGuardian-macOS-universal.zip
        bbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbbb  BreakGuardian-macOS-universal.zip
        """
        precondition(AppUpdater.parseExpectedSHA256(from: conflictSums, assetName: "BreakGuardian-macOS-universal.zip") == nil)
        let tmpFile = FileManager.default.temporaryDirectory.appendingPathComponent("bg_sha_test_\(UUID().uuidString).bin")
        try Data("hello".utf8).write(to: tmpFile)
        defer { try? FileManager.default.removeItem(at: tmpFile) }
        let computed = try AppUpdater.computeSHA256Hex(of: tmpFile)
        precondition(computed == "2cf24dba5fb0a30e26e83b2ac5b9e29e1b161e5c1fa7425e73043362938b9824")
        print("✅ AppUpdater security, SHA-256 & version checks passed")
    }
}
SWIFT
swiftc -O "$ROOT_DIR/macos/Config.swift" "$ROOT_DIR/macos/AppUpdater.swift" "$UPD_SRC" -framework AppKit -framework CryptoKit -o "$UPD_BIN"
"$UPD_BIN"
rm -f "$UPD_BIN" "$UPD_SRC"
