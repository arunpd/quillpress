#!/usr/bin/env bash
set -euo pipefail

# Usage:
#   ./scripts/build_app_bundle.sh core   -> Builds MIT Open-Source Community Edition (QuillPress.app + QuillPress-1.0.0.dmg)
#   ./scripts/build_app_bundle.sh pro    -> Builds Full Pro Edition (QuillPress Pro.app + QuillPress-Pro-1.0.0.dmg)
EDITION="${1:-pro}"
ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
VERSION="${VERSION:-1.2.0}"
BUILD_NUM="${BUILD_NUM:-120}"
DIST_DIR="$ROOT_DIR/dist"

if [ "$EDITION" = "core" ] || [ ! -d "$ROOT_DIR/Sources/QuillPressPro" ]; then
  EDITION="core"
  PRODUCT_NAME="QuillPress"
  APP_DISPLAY_NAME="QuillPress"
  BUNDLE_FILENAME="QuillPress.app"
  BUNDLE_ID="org.quillpress.QuillPress"
  DMG_FILENAME="QuillPress-${VERSION}.dmg"
  VOL_NAME="QuillPress ${VERSION}"
else
  EDITION="pro"
  PRODUCT_NAME="QuillPressProApp"
  APP_DISPLAY_NAME="QuillPress Pro"
  BUNDLE_FILENAME="QuillPress Pro.app"
  BUNDLE_ID="org.quillpress.QuillPressPro"
  DMG_FILENAME="QuillPress-Pro-${VERSION}.dmg"
  VOL_NAME="QuillPress Pro ${VERSION}"
fi

BUNDLE_DIR="$DIST_DIR/${BUNDLE_FILENAME}"
ICONSET_DIR="$DIST_DIR/AppIcon-${EDITION}.iconset"

# CommandLineTools macOS 27.2 SDK omits SwiftUIMacros plugin; fall back to 26.5 SDK outside Xcode.app
if [ -z "${SDKROOT:-}" ] && [ "$(xcode-select -p 2>/dev/null)" = "/Library/Developer/CommandLineTools" ]; then
  if [ -d "/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk" ]; then
    export SDKROOT="/Library/Developer/CommandLineTools/SDKs/MacOSX26.5.sdk"
  fi
fi

cd "$ROOT_DIR"
export CLANG_MODULE_CACHE_PATH="$ROOT_DIR/.build/cache"
echo "Building ${APP_DISPLAY_NAME} [${EDITION}] v${VERSION} (product=${PRODUCT_NAME}, SDK=${SDKROOT:-default})..."
if [[ -n "${LOCAL_BINARY_DIR:-}" ]]; then
  BIN_PATH="$LOCAL_BINARY_DIR/$PRODUCT_NAME"
else
swift build --disable-sandbox --build-system native -c release --product "$PRODUCT_NAME"

BIN_PATH="$(swift build --disable-sandbox --build-system native -c release --show-bin-path)/${PRODUCT_NAME}"

fi
rm -rf "$BUNDLE_DIR" "$ICONSET_DIR"
mkdir -p "$BUNDLE_DIR/Contents/MacOS" "$BUNDLE_DIR/Contents/Resources" "$ICONSET_DIR"
cp "$BIN_PATH" "$BUNDLE_DIR/Contents/MacOS/${PRODUCT_NAME}"
chmod +x "$BUNDLE_DIR/Contents/MacOS/${PRODUCT_NAME}"

if [ -f "$ROOT_DIR/Artwork/Lakeside.png" ]; then
  cp "$ROOT_DIR/Artwork/Lakeside.png" "$BUNDLE_DIR/Contents/Resources/"
fi
# Render bespoke QuillPress macOS AppIcon (.icns)
cat > "$DIST_DIR/gen_icon_${EDITION}.swift" << 'SWIFT'
import AppKit

let outDir = CommandLine.arguments[1]
let isPro = CommandLine.arguments.count > 2 && CommandLine.arguments[2] == "pro"
let sizes: [(Int, String)] = [
    (16, "icon_16x16.png"), (32, "icon_16x16@2x.png"),
    (32, "icon_32x32.png"), (64, "icon_32x32@2x.png"),
    (128, "icon_128x128.png"), (256, "icon_128x128@2x.png"),
    (256, "icon_256x256.png"), (512, "icon_256x256@2x.png"),
    (512, "icon_512x512.png"), (1024, "icon_512x512@2x.png")
]

for (px, filename) in sizes {
    let f = CGFloat(px)
    let size = NSSize(width: f, height: f)
    let img = NSImage(size: size)
    img.lockFocus()

    let rect = NSRect(origin: .zero, size: size)
    let insetRect = rect.insetBy(dx: f * 0.05, dy: f * 0.05)
    let path = NSBezierPath(roundedRect: insetRect, xRadius: f * 0.22, yRadius: f * 0.22)

    let grad = NSGradient(
        starting: NSColor(calibratedRed: 0.80, green: 0.24, blue: 0.17, alpha: 1.0),
        ending: NSColor(calibratedRed: isPro ? 0.42 : 0.52, green: 0.10, blue: isPro ? 0.12 : 0.09, alpha: 1.0)
    )!
    grad.draw(in: path, angle: -45)

    let innerRect = insetRect.insetBy(dx: f * 0.035, dy: f * 0.035)
    let innerPath = NSBezierPath(roundedRect: innerRect, xRadius: f * 0.19, yRadius: f * 0.19)
    NSColor(calibratedRed: 0.98, green: 0.96, blue: 0.92, alpha: 0.24).setStroke()
    innerPath.lineWidth = max(1.0, f * 0.012)
    innerPath.stroke()

    let font = NSFont(name: "Georgia-Bold", size: f * 0.58) ?? NSFont.boldSystemFont(ofSize: f * 0.56)
    let attrs: [NSAttributedString.Key: Any] = [
        .font: font,
        .foregroundColor: NSColor(calibratedRed: 0.98, green: 0.97, blue: 0.94, alpha: 1.0)
    ]
    let letter = NSAttributedString(string: "Q", attributes: attrs)
    let lSize = letter.size()
    letter.draw(at: NSPoint(x: (f - lSize.width) / 2, y: (f - lSize.height) / 2 + f * 0.015))

    if isPro {
        let cx = f * 0.76
        let cy = f * 0.77
        let r = f * 0.08
        let diamond = NSBezierPath()
        diamond.move(to: NSPoint(x: cx, y: cy + r))
        diamond.line(to: NSPoint(x: cx + r * 0.72, y: cy))
        diamond.line(to: NSPoint(x: cx, y: cy - r))
        diamond.line(to: NSPoint(x: cx - r * 0.72, y: cy))
        diamond.close()
        NSColor(calibratedRed: 0.98, green: 0.82, blue: 0.44, alpha: 1.0).setFill()
        diamond.fill()
    }

    img.unlockFocus()
    if let tiff = img.tiffRepresentation, let rep = NSBitmapImageRep(data: tiff),
       let png = rep.representation(using: .png, properties: [:]) {
        try png.write(to: URL(fileURLWithPath: "\(outDir)/\(filename)"))
    }
}
SWIFT

swift "$DIST_DIR/gen_icon_${EDITION}.swift" "$ICONSET_DIR" "$EDITION"
iconutil -c icns "$ICONSET_DIR" -o "$BUNDLE_DIR/Contents/Resources/AppIcon.icns"
rm -rf "$ICONSET_DIR" "$DIST_DIR/gen_icon_${EDITION}.swift"

cat > "$BUNDLE_DIR/Contents/Info.plist" << EOF
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key>
  <string>${APP_DISPLAY_NAME}</string>
  <key>CFBundleDisplayName</key>
  <string>${APP_DISPLAY_NAME}</string>
  <key>CFBundleIdentifier</key>
  <string>${BUNDLE_ID}</string>
  <key>CFBundleVersion</key>
  <string>${BUILD_NUM}</string>
  <key>CFBundleShortVersionString</key>
  <string>${VERSION}</string>
  <key>CFBundleURLTypes</key>
  <array>
    <dict>
      <key>CFBundleURLName</key>
      <string>${BUNDLE_ID}</string>
      <key>CFBundleURLSchemes</key>
      <array>
        <string>quillpress-${EDITION}</string>
      </array>
    </dict>
  </array>
  <key>CFBundleExecutable</key>
  <string>${PRODUCT_NAME}</string>
  <key>CFBundleIconFile</key>
  <string>AppIcon</string>
  <key>CFBundlePackageType</key>
  <string>APPL</string>
  <key>LSMinimumSystemVersion</key>
  <string>14.0</string>
  <key>NSHighResolutionCapable</key>
  <true/>
</dict>
</plist>
EOF

if [[ -n "${LOCAL_BINARY_DIR:-}" ]]; then
    codesign --force --sign - "$BUNDLE_DIR"
    echo "Local build at $BUNDLE_DIR"
    exit 0
fi
# Code Signing (Auto-detect Apple Developer ID Application cert; fallback to ad-hoc if none installed)
SIGN_IDENTITY="${DEVELOPER_ID_APP:-}"
if [ -z "$SIGN_IDENTITY" ]; then
  SIGN_IDENTITY="$(security find-identity -v -p codesigning 2>/dev/null | awk -F'"' '/Developer ID Application:/ { print $2; exit }' || true)"
fi

if [ -n "$SIGN_IDENTITY" ]; then
  echo "Signing ${BUNDLE_FILENAME} with Hardened Runtime (${SIGN_IDENTITY})..."
  codesign --force --deep --options runtime --timestamp --sign "$SIGN_IDENTITY" "$BUNDLE_DIR"
  codesign --verify --deep --strict --verbose=1 "$BUNDLE_DIR"
else
  echo "Developer ID required" >&2; exit 1

fi

DMG_STAGE="$DIST_DIR/dmg_stage_${EDITION}"
DMG_PATH="$DIST_DIR/${DMG_FILENAME}"
rm -rf "$DMG_STAGE" "$DMG_PATH"
mkdir -p "$DMG_STAGE"
cp -R "$BUNDLE_DIR" "$DMG_STAGE/"
ln -s /Applications "$DMG_STAGE/Applications"
hdiutil create -volname "${VOL_NAME}" -srcfolder "$DMG_STAGE" -ov -format UDZO "$DMG_PATH" >/dev/null
rm -rf "$DMG_STAGE"

if [ -n "$SIGN_IDENTITY" ]; then
  echo "Signing installer ${DMG_FILENAME}..."
  codesign --force --timestamp --sign "$SIGN_IDENTITY" "$DMG_PATH"

  NOTARY_PROFILE="${NOTARY_PROFILE:-QuillPressNotary}"
  if [ "${SKIP_NOTARIZE:-0}" != "1" ] && xcrun notarytool history --keychain-profile "$NOTARY_PROFILE" >/dev/null 2>&1; then
    echo "Submitting ${DMG_FILENAME} to Apple Notary Service (profile=${NOTARY_PROFILE})..."
    xcrun notarytool submit "$DMG_PATH" --keychain-profile "$NOTARY_PROFILE" --wait
    echo "Stapling notarization ticket to ${DMG_FILENAME}..."
    xcrun stapler staple "$DMG_PATH"
    xcrun stapler validate "$DMG_PATH"
    echo "NOTARIZED & STAPLED: $DMG_PATH"
  else
    echo "Missing notarization. Release blocked." >&2; exit 1
  fi
fi

echo "SUCCESS [${EDITION}]: Built $BUNDLE_DIR and installer $DMG_PATH"
