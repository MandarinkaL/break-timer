#!/bin/sh
# Сборка универсального Таймер.app (arm64 + x86_64) и архива dist/Таймер.app.zip
set -eu
cd "$(dirname "$0")"

APP_NAME="Таймер"
EXEC="BreakTimer"
BUILD="build"
APP="$BUILD/$APP_NAME.app"
DIST="dist"

rm -rf "$BUILD"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources" "$DIST"

echo "==> compiling arm64"
swiftc -swift-version 5 -O -target arm64-apple-macos13.0 main.swift -o "$BUILD/$EXEC-arm64"
echo "==> compiling x86_64"
swiftc -swift-version 5 -O -target x86_64-apple-macos13.0 main.swift -o "$BUILD/$EXEC-x86_64"

echo "==> linking universal binary"
lipo -create "$BUILD/$EXEC-arm64" "$BUILD/$EXEC-x86_64" -output "$APP/Contents/MacOS/$EXEC"
rm -f "$BUILD/$EXEC-arm64" "$BUILD/$EXEC-x86_64"

cp Info.plist "$APP/Contents/Info.plist"
printf 'APPL????' > "$APP/Contents/PkgInfo"
cp resources/bell.wav "$APP/Contents/Resources/bell.wav"
cp resources/AppIcon.icns "$APP/Contents/Resources/AppIcon.icns"

echo "==> signing (ad-hoc)"
codesign --force --deep -s - "$APP"
codesign --verify --deep --strict "$APP"

echo "==> packaging"
rm -f "$DIST/$APP_NAME.app.zip"
ditto -c -k --norsrc --keepParent "$APP" "$DIST/$APP_NAME.app.zip"

echo "Готово: $APP"
echo "Архив:  $DIST/$APP_NAME.app.zip"
