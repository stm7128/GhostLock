#!/usr/bin/env bash
# Build the 32-bit compat GhostLock helper and install it into the app.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
OUT_DIR="${OUT_DIR:-$ROOT_DIR/build}"

is_ndk_dir() {
    [ -n "${1:-}" ] && [ -d "$1/toolchains/llvm/prebuilt" ]
}

find_ndk() {
    local candidate root
    if [ -n "${NDK:-}" ]; then
        if is_ndk_dir "$NDK"; then
            printf '%s\n' "$NDK"
            return 0
        fi
        echo "[!] NDK is set but is not an Android NDK: $NDK" >&2
        return 1
    fi
    for candidate in "${ANDROID_NDK_HOME:-}" "${ANDROID_NDK_ROOT:-}"; do
        if is_ndk_dir "$candidate"; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    for root in "${ANDROID_SDK_ROOT:-}/ndk" "${ANDROID_HOME:-}/ndk" \
                "$HOME/Android/Sdk/ndk" "$HOME/Library/Android/sdk/ndk"; do
        if [ -d "$root" ]; then
            candidate="$(find "$root" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort -V | tail -n 1)"
            if is_ndk_dir "$candidate"; then
                printf '%s\n' "$candidate"
                return 0
            fi
        fi
    done
    for candidate in "$HOME"/.cache/android-ndk/* "$HOME"/android-ndk* \
                     /opt/android-ndk* /usr/local/android-ndk*; do
        if is_ndk_dir "$candidate"; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 1
}

if ! NDK="$(find_ndk)"; then
    echo "[!] Android NDK not found." >&2
    echo "    Set NDK=/path/to/android-ndk (or ANDROID_NDK_HOME / ANDROID_NDK_ROOT)." >&2
    exit 1
fi
echo "[*] NDK: $NDK"

make -C "$ROOT_DIR" NDK="$NDK" OUTDIR="$OUT_DIR" compat

SRC="$OUT_DIR/ghostlock64c"
DST="$ROOT_DIR/app/native/armeabi-v7a/libghostlock.so"
if [ ! -f "$SRC" ]; then
    echo "[!] build output missing: $SRC" >&2
    exit 1
fi

mkdir -p "$(dirname "$DST")"
cp "$SRC" "$DST"
echo "[+] native helper installed: $DST"
if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$DST"
else
    shasum -a 256 "$DST"
fi
