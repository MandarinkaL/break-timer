#!/bin/bash
# Сборка APK «Таймер» без Android Studio и Gradle:
# aapt2 -> javac -> d8 -> zipalign -> apksigner.
# Требуется: JDK 17+, Android SDK (platforms;android-35, build-tools;35.0.0).
# Пути можно переопределить переменными JAVA_HOME и ANDROID_SDK.
set -euo pipefail

cd "$(dirname "$0")"
HERE="$(pwd)"
JAVA_HOME="${JAVA_HOME:-$HOME/Library/Java/JavaVirtualMachines/temurin-17.jdk/Contents/Home}"
ANDROID_SDK="${ANDROID_SDK:-$HOME/Library/Android/sdk}"
BUILD_TOOLS="$ANDROID_SDK/build-tools/35.0.0"
ANDROID_JAR="$ANDROID_SDK/platforms/android-35/android.jar"
JAVAC="$JAVA_HOME/bin/javac"
KEYTOOL="$JAVA_HOME/bin/keytool"
KEYSTORE="${KEYSTORE:-$HOME/.android/debug.keystore}"
VERSION_NAME="20.0"
VERSION_CODE="20"

if [ ! -f "$ANDROID_JAR" ]; then
  echo "Нет Android SDK: $ANDROID_JAR" >&2
  exit 1
fi
if [ ! -x "$BUILD_TOOLS/aapt2" ]; then
  echo "Нет build-tools: $BUILD_TOOLS" >&2
  exit 1
fi

rm -rf build
mkdir -p build/gen build/classes build/dex dist
export JAVA_HOME
export PATH="$JAVA_HOME/bin:$PATH"

echo "1/6 aapt2 compile"
"$BUILD_TOOLS/aapt2" compile --dir app/src/main/res -o build/res.zip

echo "2/6 aapt2 link"
"$BUILD_TOOLS/aapt2" link -o build/base.apk \
  -I "$ANDROID_JAR" \
  --manifest app/src/main/AndroidManifest.xml \
  -R build/res.zip \
  --java build/gen \
  --min-sdk-version 26 \
  --target-sdk-version 35 \
  --version-code "$VERSION_CODE" \
  --version-name "$VERSION_NAME" \
  --auto-add-overlay

echo "3/6 javac"
find app/src/main/java build/gen -name '*.java' > build/sources.txt
"$JAVAC" -source 8 -target 8 -encoding UTF-8 -nowarn \
  -classpath "$ANDROID_JAR" \
  -d build/classes @"build/sources.txt"

echo "4/6 d8"
find build/classes -name '*.class' > build/classes.txt
"$BUILD_TOOLS/d8" --release --min-api 26 --lib "$ANDROID_JAR" \
  --output build/dex @"build/classes.txt"

echo "5/6 package"
(cd build/dex && zip -q -0 "$HERE/build/base.apk" classes.dex)
"$BUILD_TOOLS/zipalign" -f -p 4 build/base.apk build/aligned.apk

echo "6/6 sign"
if [ ! -f "$KEYSTORE" ]; then
  mkdir -p "$(dirname "$KEYSTORE")"
  "$KEYTOOL" -genkeypair -keystore "$KEYSTORE" -storepass android -keypass android \
    -alias androiddebugkey -keyalg RSA -keysize 2048 -validity 10000 \
    -dname "CN=Android Debug,O=Android,C=US" >/dev/null 2>&1
fi
OUT="dist/Timer-android-${VERSION_NAME}.apk"
"$BUILD_TOOLS/apksigner" sign \
  --ks "$KEYSTORE" --ks-pass pass:android --key-pass pass:android \
  --ks-key-alias androiddebugkey \
  --v1-signing-enabled true --v2-signing-enabled true --v3-signing-enabled true \
  --out "$OUT" build/aligned.apk
"$BUILD_TOOLS/apksigner" verify --verbose "$OUT" | head -5
echo "Готово: $HERE/$OUT"
ls -lh "$OUT"
