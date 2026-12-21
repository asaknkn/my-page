#!/bin/sh
set -eu
PROJECT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")/.." && pwd)
BUILD_DIR="$PROJECT_DIR/.schedule-cat"
APP_DIR="$BUILD_DIR/ScheduleCat.app"
mkdir -p "$APP_DIR/Contents/MacOS" "$BUILD_DIR/module-cache" "$BUILD_DIR/tmp"
cat > "$APP_DIR/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>schedule-cat</string>
<key>CFBundleIdentifier</key><string>local.my-page.schedule-cat</string>
<key>CFBundleName</key><string>予定の猫</string>
<key>CFBundlePackageType</key><string>APPL</string>
<key>CFBundleVersion</key><string>1</string>
<key>LSUIElement</key><true/>
<key>NSCalendarsFullAccessUsageDescription</key><string>次の予定の名前と開始までの分数を猫が表示するため、カレンダーを読みます。予定の追加・変更はしません。</string>
</dict></plist>
PLIST
if [ ! -x "$APP_DIR/Contents/MacOS/schedule-cat" ] || [ "$PROJECT_DIR/tools/ScheduleCat.swift" -nt "$APP_DIR/Contents/MacOS/schedule-cat" ]; then
    TMPDIR="$BUILD_DIR/tmp" CLANG_MODULE_CACHE_PATH="$BUILD_DIR/module-cache" \
        swiftc -module-cache-path "$BUILD_DIR/module-cache" "$PROJECT_DIR/tools/ScheduleCat.swift" \
        -o "$APP_DIR/Contents/MacOS/schedule-cat"
fi
"$APP_DIR/Contents/MacOS/schedule-cat" --check-schedule
if [ "${1:-}" = "--check" ]; then exit 0; fi
open "$APP_DIR"
