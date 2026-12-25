#!/usr/bin/env bash
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${1:-2.7.1}"
CLEAN_VERSION="${VERSION#v}"
if [[ ! "$CLEAN_VERSION" =~ ^[0-9]+(\.[0-9]+)*$ ]]; then
  echo "❌ Invalid release version '$VERSION' (expected numeric semver like 2.5.1)" >&2
  exit 1
fi
BUILD_NUMBER="${CLEAN_VERSION//./}"
if [[ ! "$BUILD_NUMBER" =~ ^[0-9]+$ ]]; then
  BUILD_NUMBER="1"
fi

DIST_DIR="$ROOT_DIR/.build/dist"
APP_NAME="BreakGuardian.app"
APP_DIR="$DIST_DIR/$APP_NAME"
DMG_PATH="$DIST_DIR/BreakGuardian-macOS-universal.dmg"
ZIP_PATH="$DIST_DIR/BreakGuardian-macOS-universal.zip"

cd "$ROOT_DIR"

echo "1/5 Building Universal Binary (arm64 + x86_64)..."
swift build -c release --arch arm64 --arch x86_64
BIN_DIR="$(swift build -c release --arch arm64 --arch x86_64 --show-bin-path)"
BIN_PATH="$BIN_DIR/BreakGuardian"
RES_BUNDLE="$BIN_DIR/BreakGuardian_BreakGuardian.bundle"

if [[ ! -x "$BIN_PATH" || ! -d "$RES_BUNDLE" ]]; then
  echo "❌ Missing release binary or resource bundle in $BIN_DIR" >&2
  exit 1
fi

echo "Architectures: $(lipo -info "$BIN_PATH")"

echo "2/5 Assembling $APP_NAME bundle..."
rm -rf "$APP_DIR" "$DMG_PATH" "$DMG_PATH.sha256" "$ZIP_PATH" "$ZIP_PATH.sha256"
mkdir -p "$APP_DIR/Contents/MacOS" "$APP_DIR/Contents/Resources"

cp "$BIN_PATH" "$APP_DIR/Contents/MacOS/BreakGuardian"
chmod 755 "$APP_DIR/Contents/MacOS/BreakGuardian"
cp -R "$RES_BUNDLE" "$APP_DIR/Contents/Resources/"
cp -R "$ROOT_DIR/ui" "$APP_DIR/Contents/Resources/ui"

echo "3/5 Generating AppIcon.icns..."
ICONSET_DIR="$(mktemp -d /tmp/bg_icon.XXXXXX)/AppIcon.iconset"
mkdir -p "$ICONSET_DIR"
BASE_PNG="$ICONSET_DIR/icon_1024.png"

swift - "$ROOT_DIR/ui/assets/bunny-sprites.png" "$BASE_PNG" <<'SWIFT'
import AppKit
import Foundation

let args = CommandLine.arguments
let spriteURL = URL(fileURLWithPath: args[1])
let outURL = URL(fileURLWithPath: args[2])

guard let spriteImg = NSImage(contentsOf: spriteURL),
      let cgSprite = spriteImg.cgImage(forProposedRect: nil, context: nil, hints: nil) else {
    fputs("Failed to load bunny-sprites.png\n", stderr)
    exit(1)
}

// Focus row (row 2 of 10, col 0 of 3 -> pixel y=384..576, x=0..192 in top-down space)
let cellW = cgSprite.width / 3
let cellH = cgSprite.height / 10
let cropRect = CGRect(x: 0, y: cellH * 2, width: cellW, height: cellH)
guard let cropped = cgSprite.cropping(to: cropRect) else {
    fputs("Failed to crop sprite cell\n", stderr)
    exit(1)
}

let size: CGFloat = 1024
let rep = NSBitmapImageRep(
    bitmapDataPlanes: nil,
    pixelsWide: Int(size),
    pixelsHigh: Int(size),
    bitsPerSample: 8,
    samplesPerPixel: 4,
    hasAlpha: true,
    isPlanar: false,
    colorSpaceName: .deviceRGB,
    bytesPerRow: 0,
    bitsPerPixel: 0
)!
NSGraphicsContext.saveGraphicsState()
NSGraphicsContext.current = NSGraphicsContext(bitmapImageRep: rep)

let bounds = NSRect(x: 0, y: 0, width: size, height: size).insetBy(dx: 48, dy: 48)
let path = NSBezierPath(roundedRect: bounds, xRadius: 210, yRadius: 210)
let grad = NSGradient(colors: [
    NSColor(calibratedRed: 0.055, green: 0.067, blue: 0.098, alpha: 1.0),
    NSColor(calibratedRed: 0.098, green: 0.125, blue: 0.180, alpha: 1.0)
])!
grad.draw(in: path, angle: -90)

NSColor(calibratedWhite: 1.0, alpha: 0.14).setStroke()
path.lineWidth = 10
path.stroke()

let bunnyImage = NSImage(cgImage: cropped, size: NSSize(width: cellW, height: cellH))
let bunnyRect = NSRect(x: (size - 640) / 2, y: (size - 640) / 2 - 12, width: 640, height: 640)
bunnyImage.draw(in: bunnyRect, from: .zero, operation: .sourceOver, fraction: 1.0)

NSGraphicsContext.restoreGraphicsState()
if let png = rep.representation(using: .png, properties: [:]) {
    try png.write(to: outURL)
}
SWIFT

for sz in 16 32 128 256 512; do
  sips -z "$sz" "$sz" "$BASE_PNG" --out "$ICONSET_DIR/icon_${sz}x${sz}.png" >/dev/null
  double=$((sz * 2))
  sips -z "$double" "$double" "$BASE_PNG" --out "$ICONSET_DIR/icon_${sz}x${sz}@2x.png" >/dev/null
done
rm -f "$BASE_PNG"
iconutil -c icns "$ICONSET_DIR" -o "$APP_DIR/Contents/Resources/AppIcon.icns"
rm -rf "$(dirname "$ICONSET_DIR")"

cat > "$APP_DIR/Contents/Info.plist" <<EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>CFBundleDevelopmentRegion</key>
    <string>en</string>
    <key>CFBundleDisplayName</key>
    <string>Break Guardian</string>
    <key>CFBundleExecutable</key>
    <string>BreakGuardian</string>
    <key>CFBundleIconFile</key>
    <string>AppIcon</string>
    <key>CFBundleIdentifier</key>
    <string>com.mmbblue.breakguardian</string>
    <key>CFBundleInfoDictionaryVersion</key>
    <string>6.0</string>
    <key>CFBundleName</key>
    <string>BreakGuardian</string>
    <key>CFBundlePackageType</key>
    <string>APPL</string>
    <key>CFBundleShortVersionString</key>
    <string>${CLEAN_VERSION}</string>
    <key>CFBundleVersion</key>
    <string>${BUILD_NUMBER}</string>
    <key>LSMinimumSystemVersion</key>
    <string>13.0</string>
    <key>LSUIElement</key>
    <true/>
    <key>NSHighResolutionCapable</key>
    <true/>
</dict>
</plist>
EOF

echo "4/5 Ad-hoc codesigning & verifying $APP_NAME..."
codesign --force --deep --sign - "$APP_DIR"
codesign --verify --deep --strict "$APP_DIR"
ISOLATED_DIR="$(mktemp -d /tmp/bg_isolated_verify.XXXXXX)"
cp -R "$APP_DIR" "$ISOLATED_DIR/$APP_NAME"
DOCTOR_OUT="$("$ISOLATED_DIR/$APP_NAME/Contents/MacOS/BreakGuardian" --doctor)"
rm -rf "$ISOLATED_DIR"
echo "$DOCTOR_OUT" | grep -Eq "UI assets +: (/private)?/tmp/bg_isolated_verify" || {
  echo "❌ Isolated .app failed UI resource bundle resolution:" >&2
  echo "$DOCTOR_OUT" >&2
  exit 1
}
echo "✅ Isolated .app resolved UI assets inside bundle cleanly"

echo "5/6 Creating universal macOS .dmg installer..."
DMG_STAGE="$(mktemp -d /tmp/bg_dmg.XXXXXX)"
cp -R "$APP_DIR" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"
cat > "$DMG_STAGE/If macOS blocks app - READ ME.txt" <<'TXT'
Break Guardian — First Launch Guide (Unsigned Indie App)
======================================================

1. FIRST drag BreakGuardian.app onto the Applications shortcut
   (never open it directly from inside this read-only disk image).

2. Because this open-source app is not notarized with a paid Apple
   Developer ID ($99/yr), macOS Gatekeeper may show "Apple could
   not verify BreakGuardian.app" / "Move to Trash".

   Do NOT move it to Trash. Click "Done", then open Terminal and run:

   xattr -dr com.apple.quarantine /Applications/BreakGuardian.app && open /Applications/BreakGuardian.app

3. On first launch, the in-app Welcome wizard will guide you through
   language (EN/FR), your music app, and where to save daily logs.
TXT
touch "$DMG_STAGE/.metadata_never_index"
DMG_BUILT=0
if diskutil image create from --help >/dev/null 2>&1; then
  if diskutil image create from --volumeName "Break Guardian" --format UDZO "$DMG_STAGE" "$DMG_PATH" >/dev/null 2>&1; then
    DMG_BUILT=1
  fi
fi
if [[ "$DMG_BUILT" -ne 1 ]]; then
  for attempt in 1 2 3; do
    if hdiutil create -volname "Break Guardian" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG_PATH" >/dev/null 2>&1; then
      DMG_BUILT=1
      break
    fi
    sleep 2
  done
fi
if [[ "$DMG_BUILT" -ne 1 ]]; then
  hdiutil create -volname "Break Guardian" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG_PATH"
fi
rm -rf "$DMG_STAGE"
hdiutil verify "$DMG_PATH" >/dev/null

echo "6/6 Generating zip & SHA-256 checksums..."
ditto -c -k --sequesterRsrc --keepParent "$APP_DIR" "$ZIP_PATH"
(cd "$DIST_DIR" && shasum -a 256 "$(basename "$DMG_PATH")" "$(basename "$ZIP_PATH")" > "SHA256SUMS.txt")

echo "✅ Release artifacts ready:"
ls -lh "$DMG_PATH" "$ZIP_PATH" "$DIST_DIR/SHA256SUMS.txt"
cat "$DIST_DIR/SHA256SUMS.txt"
