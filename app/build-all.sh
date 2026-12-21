#!/usr/bin/env bash
# Unified Linux/macOS/WSL build: APatch -> libghostlock.so -> kernelpatch.ko -> APK.
set -euo pipefail

APP_DIR="$(cd "$(dirname "$0")" && pwd)"
ROOT_DIR="$(cd "$APP_DIR/.." && pwd)"

SKIP_APATCH=0
SKIP_NATIVE=0
SKIP_KERNELPATCH=0
FORCE_APATCH=0
APATCH_TAG="${APATCH_TAG:-11282}"
NDK="${NDK:-}"
KERNEL_DIR="${KERNEL_DIR:-}"
KP_DIR="${KP_DIR:-}"

usage() {
    cat <<'USAGE'
Usage: build-all.sh [options]
  --skip-apatch          Skip APatch APK/apd/busybox fetch
  --skip-native          Skip libghostlock.so build
  --skip-kernelpatch     Skip kernelpatch.ko build
  --force-apatch         Re-download APatch assets
  --apatch-tag <tag>     APatch release tag (default: 11282)
  --ndk <path>           Android NDK path for build-native.sh
  --kernel-dir <path>    XZ3 kernel tree path for build-kernelpatch.sh
  --kp-dir <path>        KernelPatch source path for build-kernelpatch.sh
  -h, --help             Show this help
Environment: APATCH_TAG, NDK, KERNEL_DIR, KP_DIR, ANDROID_SDK_ROOT/ANDROID_HOME, JAVA_HOME
USAGE
}

while [ $# -gt 0 ]; do
    case "$1" in
        --skip-apatch) SKIP_APATCH=1; shift ;;
        --skip-native) SKIP_NATIVE=1; shift ;;
        --skip-kernelpatch) SKIP_KERNELPATCH=1; shift ;;
        --force-apatch) FORCE_APATCH=1; shift ;;
        --apatch-tag) APATCH_TAG="${2:?missing value for --apatch-tag}"; shift 2 ;;
        --ndk) NDK="${2:?missing value for --ndk}"; shift 2 ;;
        --kernel-dir) KERNEL_DIR="${2:?missing value for --kernel-dir}"; shift 2 ;;
        --kp-dir) KP_DIR="${2:?missing value for --kp-dir}"; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "[!] Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

if [ "$SKIP_APATCH" != "1" ]; then
    echo "== fetch-apatch.sh =="
    args=(--tag "$APATCH_TAG")
    if [ "$FORCE_APATCH" = "1" ]; then
        args+=(--force)
    fi
    "$APP_DIR/fetch-apatch.sh" "${args[@]}"
fi

if [ "$SKIP_NATIVE" != "1" ]; then
    echo "== build-native.sh =="
    if [ -n "$NDK" ]; then
        NDK="$NDK" "$APP_DIR/build-native.sh"
    else
        "$APP_DIR/build-native.sh"
    fi
fi

if [ "$SKIP_KERNELPATCH" != "1" ]; then
    echo "== build-kernelpatch.sh =="
    env_args=()
    if [ -n "$KERNEL_DIR" ]; then
        env_args+=("KERNEL_DIR=$KERNEL_DIR")
    fi
    if [ -n "$KP_DIR" ]; then
        env_args+=("KP_DIR=$KP_DIR")
    fi
    if [ ${#env_args[@]} -gt 0 ]; then
        env "${env_args[@]}" "$APP_DIR/build-kernelpatch.sh"
    else
        "$APP_DIR/build-kernelpatch.sh"
    fi
fi

echo "== build-apk.sh =="
"$APP_DIR/build-apk.sh"
