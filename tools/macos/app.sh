#!/bin/bash
# Copyright (c) 2026 Andrew Christison. BSD licence, see LICENSE.
# app.sh - puts the browser for both kinds of Macs into one program that the Finder knows:
#   ./build.sh macos x86_64 src/chrome/app/blaise.pas; ./build.sh macos aarch64 src/chrome/app/blaise.pas
#   tools/macos/app.sh [folder]
# There it makes BLAISE.app, and BLAISE.zip for giving it away. Needs llvm-lipo, which tools/setup.sh macos asks for, and
# no Mac.
# It has no signature by Apple. So a Mac that has got it from the web opens it only from the menu of the right mouse
# button the first time, or from macOS 15 on after "Open Anyway" in the settings.
set -eo pipefail
cd "$(dirname "$0")/../.."
OUT=${1:-build/macos}; APP=$OUT/BLAISE.app
LIPO=$(command -v llvm-lipo || ls /usr/lib/llvm-*/bin/llvm-lipo 2>/dev/null | tail -1)
[ -n "$LIPO" ] || { echo "app.sh: llvm-lipo is missing" >&2; exit 1; }
rm -rf "$APP" "$OUT/BLAISE.zip"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
"$LIPO" -create build/macos-x86_64/blaise build/macos-aarch64/blaise -output "$APP/Contents/MacOS/blaise"
chmod 755 "$APP/Contents/MacOS/blaise"
cp LICENSE THIRD-PARTY.md "$APP/Contents/Resources/"
cp -r licences "$APP/Contents/Resources/"
printf 'APPL????' > "$APP/Contents/PkgInfo"
# NSHighResolutionCapable: or else a screen with small pixels would show a picture that was made larger afterwards.
# The architecture's oldest system for ARM is 11 in any case.
cat > "$APP/Contents/Info.plist" <<'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
  <key>CFBundleName</key><string>BLAISE</string>
  <key>CFBundleDisplayName</key><string>BLAISE</string>
  <key>CFBundleIdentifier</key><string>io.github.telperion2025.blaise</string>
  <key>CFBundleExecutable</key><string>blaise</string>
  <key>CFBundlePackageType</key><string>APPL</string>
  <key>CFBundleInfoDictionaryVersion</key><string>6.0</string>
  <key>CFBundleShortVersionString</key><string>0.6</string>
  <key>CFBundleVersion</key><string>6</string>
  <key>LSMinimumSystemVersion</key><string>10.11</string>
  <key>NSHighResolutionCapable</key><true/>
  <key>NSPrincipalClass</key><string>NSApplication</string>
</dict>
</plist>
EOF
(cd "$OUT" && python3 - <<'EOF'
# a zip that keeps which file is a program, whatever system made it
import os, zipfile
with zipfile.ZipFile("BLAISE.zip", "w", zipfile.ZIP_DEFLATED) as z:
    for folder, folders, files in sorted(os.walk("BLAISE.app")):
        folders.sort()
        for name in sorted(files):
            path = os.path.join(folder, name)
            info = zipfile.ZipInfo.from_file(path)
            info.compress_type = zipfile.ZIP_DEFLATED
            info.external_attr = (0o100000 | (0o755 if folder.endswith("MacOS") else 0o644)) << 16
            with open(path, "rb") as f:
                z.writestr(info, f.read())
EOF
)
echo "$APP"
