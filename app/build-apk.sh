#!/usr/bin/env bash
# Build XZ3GhostLock-debug.apk on Linux/macOS (or WSL with a Linux Android SDK).
set -euo pipefail

APP_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$APP_DIR/.." && pwd)"
BUILD_DIR="$APP_DIR/build"

is_sdk_dir() {
    [ -n "${1:-}" ] && [ -d "$1/build-tools" ] && [ -d "$1/platforms" ]
}

find_sdk() {
    local candidate
    for candidate in "${ANDROID_SDK_ROOT:-}" "${ANDROID_HOME:-}" \
                     "$HOME/Android/Sdk" "$HOME/Library/Android/sdk" \
                     /opt/android-sdk /opt/android /usr/lib/android-sdk \
                     /usr/local/lib/android/sdk; do
        if is_sdk_dir "$candidate"; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 1
}

find_build_tools() {
    local sdk="$1"
    local root="$sdk/build-tools"
    local newest
    if [ -n "${ANDROID_BUILD_TOOLS:-}" ]; then
        if [ -d "$root/$ANDROID_BUILD_TOOLS" ]; then
            printf '%s\n' "$root/$ANDROID_BUILD_TOOLS"
            return 0
        fi
        return 1
    fi
    if [ -d "$root/37.0.0" ]; then
        printf '%s\n' "$root/37.0.0"
        return 0
    fi
    newest="$(find "$root" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort -V | tail -n 1)"
    [ -n "$newest" ] && printf '%s\n' "$newest"
}

find_platform() {
    local sdk="$1"
    local root="$sdk/platforms"
    local newest
    if [ -n "${ANDROID_PLATFORM:-}" ]; then
        if [ -f "$root/$ANDROID_PLATFORM/android.jar" ]; then
            printf '%s\n' "$root/$ANDROID_PLATFORM/android.jar"
            return 0
        fi
        return 1
    fi
    if [ -f "$root/android-36/android.jar" ]; then
        printf '%s\n' "$root/android-36/android.jar"
        return 0
    fi
    newest="$(find "$root" -mindepth 1 -maxdepth 1 -type d -name 'android-*' 2>/dev/null | sort -V | tail -n 1)"
    [ -n "$newest" ] && [ -f "$newest/android.jar" ] && printf '%s\n' "$newest/android.jar"
}

find_java_bin() {
    local candidate
    if [ -n "${JAVA_HOME:-}" ]; then
        if [ -x "$JAVA_HOME/bin/javac" ] && [ -x "$JAVA_HOME/bin/jar" ] && [ -x "$JAVA_HOME/bin/keytool" ]; then
            printf '%s\n' "$JAVA_HOME/bin"
            return 0
        fi
        echo "[!] JAVA_HOME is set but javac/jar/keytool were not found: $JAVA_HOME" >&2
        return 1
    fi
    for candidate in /opt/android-studio/jbr/bin /opt/android-studio/jre/bin \
                     "$HOME/Android Studio/jbr/bin" \
                     "/Applications/Android Studio.app/Contents/jbr/Contents/Home/bin"; do
        if [ -x "$candidate/javac" ] && [ -x "$candidate/jar" ] && [ -x "$candidate/keytool" ]; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    if command -v javac >/dev/null 2>&1 && command -v jar >/dev/null 2>&1 && command -v keytool >/dev/null 2>&1; then
        dirname "$(command -v javac)"
        return 0
    fi
    return 1
}

if ! SDK="$(find_sdk)"; then
    echo "[!] Android SDK not found." >&2
    echo "    Set ANDROID_SDK_ROOT or ANDROID_HOME." >&2
    exit 1
fi
if ! BT="$(find_build_tools "$SDK")"; then
    echo "[!] Android build-tools not found under $SDK/build-tools" >&2
    echo "    Set ANDROID_BUILD_TOOLS (default 37.0.0)." >&2
    exit 1
fi
if ! PLATFORM_JAR="$(find_platform "$SDK")"; then
    echo "[!] Android platform android.jar not found under $SDK/platforms" >&2
    echo "    Set ANDROID_PLATFORM (default android-36)." >&2
    exit 1
fi
if ! JAVA_BIN="$(find_java_bin)"; then
    echo "[!] JDK not found." >&2
    echo "    Set JAVA_HOME or install javac/jar/keytool in PATH." >&2
    exit 1
fi
export PATH="$JAVA_BIN:$PATH"
if [ -z "${JAVA_HOME:-}" ]; then
    export JAVA_HOME="$(cd "$JAVA_BIN/.." && pwd)"
fi

AAPT2="$BT/aapt2"
D8="$BT/d8"
ZIPALIGN="$BT/zipalign"
APKSIGNER="$BT/apksigner"
for tool in "$AAPT2" "$D8" "$ZIPALIGN" "$APKSIGNER"; do
    if [ ! -x "$tool" ]; then
        echo "[!] Required tool not executable: $tool" >&2
        exit 1
    fi
done
if ! command -v python3 >/dev/null 2>&1; then
    echo "[!] python3 is required to add classes.dex and native lib to the APK." >&2
    exit 1
fi

for p in \
    "$APP_DIR/assets/kernelpatch.ko" \
    "$APP_DIR/assets/apd" \
    "$APP_DIR/assets/busybox" \
    "$APP_DIR/assets/APatch.apk" \
    "$APP_DIR/native/armeabi-v7a/libghostlock.so"; do
    if [ ! -f "$p" ]; then
        echo "[!] missing prebuilt file: $p" >&2
        exit 1
    fi
done

echo "[*] SDK: $SDK"
echo "[*] Build tools: $BT"
echo "[*] Platform: $PLATFORM_JAR"
echo "[*] Java: $JAVA_BIN"

rm -rf "$BUILD_DIR"
mkdir -p "$BUILD_DIR/classes" "$BUILD_DIR/dex" "$BUILD_DIR/gen"

echo "== aapt2 compile =="
RES_ZIP="$BUILD_DIR/res.zip"
"$AAPT2" compile --dir "$APP_DIR/res" -o "$RES_ZIP"

echo "== aapt2 link =="
BASE_APK="$BUILD_DIR/base.apk"
"$AAPT2" link -o "$BASE_APK" -I "$PLATFORM_JAR" \
    --manifest "$APP_DIR/AndroidManifest.xml" \
    --min-sdk-version 29 --target-sdk-version 29 \
    --version-code 1 --version-name 1.0 \
    -A "$APP_DIR/assets" --java "$BUILD_DIR/gen" "$RES_ZIP"

echo "== javac =="
mapfile -t JAVA_FILES < <(find "$APP_DIR/src" "$BUILD_DIR/gen" -name '*.java' -type f | sort)
"$JAVA_BIN/javac" -encoding UTF-8 -source 8 -target 8 \
    -bootclasspath "$PLATFORM_JAR" -classpath "$PLATFORM_JAR" \
    -d "$BUILD_DIR/classes" "${JAVA_FILES[@]}"

echo "== jar + d8 =="
CLASSES_JAR="$BUILD_DIR/classes.jar"
"$JAVA_BIN/jar" cf "$CLASSES_JAR" -C "$BUILD_DIR/classes" .
"$D8" --min-api 29 --lib "$PLATFORM_JAR" --output "$BUILD_DIR/dex" "$CLASSES_JAR"
DEX_FILE="$BUILD_DIR/dex/classes.dex"
[ -f "$DEX_FILE" ] || { echo "[!] classes.dex missing" >&2; exit 1; }

echo "== add classes.dex and native lib =="
python3 - "$BASE_APK" "$DEX_FILE" "$APP_DIR/native/armeabi-v7a/libghostlock.so" <<'PY'
import sys, zipfile
apk, dex, lib = sys.argv[1], sys.argv[2], sys.argv[3]
with zipfile.ZipFile(apk, 'a', compression=zipfile.ZIP_DEFLATED) as z:
    names = set(z.namelist())
    if 'classes.dex' in names or 'lib/armeabi-v7a/libghostlock.so' in names:
        raise SystemExit('APK already contains target entries')
    z.write(dex, 'classes.dex')
    z.write(lib, 'lib/armeabi-v7a/libghostlock.so')
PY

echo "== zipalign =="
ALIGNED="$BUILD_DIR/aligned.apk"
"$ZIPALIGN" -f -p 4 "$BASE_APK" "$ALIGNED"

echo "== apksigner =="
KS="$APP_DIR/debug.keystore"
if [ ! -f "$KS" ]; then
    "$JAVA_BIN/keytool" -genkeypair -keystore "$KS" -storepass android -keypass android \
        -alias androiddebugkey -dname "CN=Android Debug,O=Android,C=US" \
        -keyalg RSA -keysize 2048 -validity 10000
fi
OUT_APK="$BUILD_DIR/XZ3GhostLock-debug.apk"
"$APKSIGNER" sign --ks "$KS" --ks-pass pass:android --key-pass pass:android \
    --out "$OUT_APK" "$ALIGNED"

echo "== verify =="
"$APKSIGNER" verify --verbose "$OUT_APK"
echo "[+] APK: $OUT_APK"
ls -lh "$OUT_APK"
