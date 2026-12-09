#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")"

swift build -c debug

mkdir -p build
stage=$(mktemp -d build/package.XXXXXX)
trap 'rm -rf "$stage"' EXIT
APP="$stage/MouseHeading.app"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"
cp .build/debug/MouseHeading "$APP/Contents/MacOS/MouseHeading"
cp App/Info.plist "$APP/Contents/Info.plist"
cp App/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"
cp -R App/*.lproj "$APP/Contents/Resources/"
# 固定身份。若每次编译都换成新的 cdhash，系统设置里辅助功能仍显示已打开，进程却不被信任。
codesign --force --sign - --identifier com.mouseheading.app \
    -r '=designated => identifier "com.mouseheading.app"' \
    "$APP"
codesign --verify --strict "$APP"
rm -rf build/MouseHeading.app
mv "$APP" build/MouseHeading.app
killall MouseHeading 2>/dev/null || true
open build/MouseHeading.app
