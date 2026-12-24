#!/usr/bin/env bash
# Puts the cinema browser and Chromium together as a macOS app (without window and Dock icon).
# Usage: tools/cinema_browser/bundle_mac.sh <cargo target dir>/release <output dir>
set -euo pipefail
[ $# -eq 2 ] || { echo "Usage: bundle_mac.sh <release dir> <output dir>" >&2; exit 2; }
BIN="$1"
APP="$2/Nivo Cinema.app"
NAME="nivo-cinema"
FRAMEWORK="Chromium Embedded Framework.framework"
SOURCE="$(find "$BIN/build" -maxdepth 6 -type d -name "$FRAMEWORK" -print -quit)"
[ -n "$SOURCE" ] || { echo "Chromium not found below $BIN/build" >&2; exit 1; }

# make_app <path> <executable name> <binary>
make_app() {
	mkdir -p "$1/Contents/MacOS"
	cp "$3" "$1/Contents/MacOS/$2"
	cat > "$1/Contents/Info.plist" <<-PLIST
		<?xml version="1.0" encoding="UTF-8"?>
		<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
		<plist version="1.0"><dict>
		<key>CFBundleExecutable</key><string>$2</string>
		<key>CFBundleIdentifier</key><string>city.nivo.cinema${4:-}</string>
		<key>CFBundleName</key><string>$2</string>
		<key>CFBundlePackageType</key><string>APPL</string>
		<key>CFBundleVersion</key><string>1</string>
		<key>LSMinimumSystemVersion</key><string>12.0</string>
		<key>LSUIElement</key><true/>
		</dict></plist>
	PLIST
}

rm -rf "$APP"
make_app "$APP" "$NAME" "$BIN/$NAME"
mkdir -p "$APP/Contents/Frameworks"
cp -R "$SOURCE" "$APP/Contents/Frameworks/"
for kind in "" " (GPU)" " (Renderer)" " (Plugin)" " (Alerts)"; do
	make_app "$APP/Contents/Frameworks/$NAME Helper$kind.app" "$NAME Helper$kind" "$BIN/$NAME-helper" ".helper"
done
LICENSES="$APP/Contents/Resources/licenses"
mkdir -p "$LICENSES"
ARCHIVE="$(find "$BIN/build" -maxdepth 3 -name "cef_binary_*.tar.bz2" -print -quit)"
[ -n "$ARCHIVE" ] || { echo "Chromium archive with the licenses not found" >&2; exit 1; }
tar xjf "$ARCHIVE" -C "$LICENSES" --strip-components 1 --include '*/LICENSE.txt' --include '*/CREDITS.html'
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
python3 "$ROOT/tools/gen_rust_licenses.py" "$ROOT/native/cinema_browser" "$LICENSES/rust_packages.json"
for helper in "$APP/Contents/Frameworks/"*.app; do codesign --force --sign - "$helper"; done
codesign --force --sign - "$APP/Contents/Frameworks/$FRAMEWORK"
codesign --force --sign - "$APP"
echo "$APP"
