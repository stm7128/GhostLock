#!/usr/bin/env bash
# Fetch APatch Manager APK and extract apd/busybox for Linux/macOS/WSL.
set -euo pipefail

APP_DIR="$(cd "$(dirname "$0")" && pwd)"
TAG="${APATCH_TAG:-11282}"
USE_LATEST="${USE_LATEST:-0}"
OUT_DIR="${OUT_DIR:-$APP_DIR/assets}"
EXPECTED_SHA256="${EXPECTED_SHA256:-}"
FORCE="${FORCE:-0}"

usage() {
    cat <<'USAGE'
Usage: fetch-apatch.sh [options]
  --tag <tag>              APatch release tag (default: 11282)
  --use-latest             Fetch the latest release instead of --tag
  --out-dir <dir>          Output directory (default: app/assets)
  --expected-sha256 <hex>  Verify downloaded APK SHA-256
  --force, -f              Re-download even if assets exist
  -h, --help               Show this help
Environment: APATCH_TAG, USE_LATEST, OUT_DIR, EXPECTED_SHA256, FORCE
USAGE
}

while [ $# -gt 0 ]; do
    case "$1" in
        --tag) TAG="${2:?missing value for --tag}"; shift 2 ;;
        --use-latest) USE_LATEST=1; shift ;;
        --out-dir) OUT_DIR="${2:?missing value for --out-dir}"; shift 2 ;;
        --expected-sha256) EXPECTED_SHA256="${2:?missing value for --expected-sha256}"; shift 2 ;;
        --force|-f) FORCE=1; shift ;;
        -h|--help) usage; exit 0 ;;
        *) echo "[!] Unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

APK_OUT="$OUT_DIR/APatch.apk"
APD_OUT="$OUT_DIR/apd"
BUSYBOX_OUT="$OUT_DIR/busybox"
KP_OUT="$OUT_DIR/kernelpatch.ko"

if [ "$FORCE" != "1" ] && [ -f "$APK_OUT" ] && [ -f "$APD_OUT" ] && [ -f "$BUSYBOX_OUT" ]; then
    echo "[*] APatch.apk, apd, and busybox already exist in $OUT_DIR (use --force to re-download)."
    if [ ! -f "$KP_OUT" ]; then
        echo "[!] Note: kernelpatch.ko is not in $OUT_DIR. It is not included in APatch Manager releases and must be supplied separately."
    fi
    exit 0
fi

for cmd in python3; do
    command -v "$cmd" >/dev/null 2>&1 || { echo "[!] $cmd is required" >&2; exit 1; }
done
if ! command -v curl >/dev/null 2>&1 && ! command -v wget >/dev/null 2>&1; then
    echo "[!] curl or wget is required to download APatch." >&2
    exit 1
fi

mkdir -p "$OUT_DIR"
TMP_DIR="$(mktemp -d)"
trap 'rm -rf "$TMP_DIR"' EXIT

if [ "$USE_LATEST" = "1" ]; then
    API_URL="https://api.github.com/repos/bmax121/APatch/releases/latest"
else
    API_URL="https://api.github.com/repos/bmax121/APatch/releases/tags/$TAG"
fi
echo "[*] Fetching release metadata: $API_URL"

if command -v curl >/dev/null 2>&1; then
    curl -fsSL -H "User-Agent: ghostlock-fetch-apatch" \
        -H "Accept: application/vnd.github+json" \
        "$API_URL" -o "$TMP_DIR/release.json"
else
    wget -q --user-agent="ghostlock-fetch-apatch" \
        --header="Accept: application/vnd.github+json" \
        -O "$TMP_DIR/release.json" "$API_URL"
fi

DOWNLOAD_URL="$(python3 - "$TMP_DIR/release.json" <<'PY'
import json, sys
data = json.load(open(sys.argv[1], encoding='utf-8'))
assets = data.get('assets', [])
candidates = [a for a in assets if a.get('name', '').endswith('.apk') and 'debug' not in a.get('name', '').lower()]
if not candidates:
    candidates = [a for a in assets if a.get('name', '').endswith('.apk')]
if not candidates:
    raise SystemExit("No APK asset found in release '%s'." % data.get('tag_name', '?'))
print(candidates[0]['browser_download_url'])
PY
)"

TMP_APK="$TMP_DIR/apatch.apk"
echo "[*] Downloading $DOWNLOAD_URL"
if command -v curl >/dev/null 2>&1; then
    curl -fsSL -H "User-Agent: ghostlock-fetch-apatch" "$DOWNLOAD_URL" -o "$TMP_APK"
else
    wget -q --user-agent="ghostlock-fetch-apatch" -O "$TMP_APK" "$DOWNLOAD_URL"
fi

if command -v sha256sum >/dev/null 2>&1; then
    ACTUAL_SHA="$(sha256sum "$TMP_APK" | awk '{print $1}')"
else
    ACTUAL_SHA="$(shasum -a 256 "$TMP_APK" | awk '{print $1}')"
fi
echo "[*] SHA-256: $ACTUAL_SHA"
if [ -n "$EXPECTED_SHA256" ]; then
    WANT="$(printf '%s' "$EXPECTED_SHA256" | tr 'A-F' 'a-f')"
    if [ "$ACTUAL_SHA" != "$WANT" ]; then
        echo "[!] SHA-256 mismatch! Expected: $WANT, Actual: $ACTUAL_SHA" >&2
        exit 1
    fi
    echo "[+] SHA-256 verified."
fi

python3 - "$TMP_APK" "$APD_OUT" "$BUSYBOX_OUT" <<'PY'
import sys, zipfile
apk, apd_out, bb_out = sys.argv[1], sys.argv[2], sys.argv[3]
with zipfile.ZipFile(apk, 'r') as z:
    names = set(z.namelist())
    for src, dst, label in (
        ('lib/arm64-v8a/libapd.so', apd_out, 'apd'),
        ('lib/arm64-v8a/libbusybox.so', bb_out, 'busybox'),
    ):
        if src not in names:
            raise SystemExit("Missing entry '%s' inside APK." % src)
        print("[*] Extracting %s -> %s" % (src, dst))
        with z.open(src) as fin, open(dst, 'wb') as fout:
            fout.write(fin.read())
PY
cp "$TMP_APK" "$APK_OUT"
echo "[+] Saved APatch.apk, apd, and busybox to $OUT_DIR"

if [ ! -f "$KP_OUT" ]; then
    echo "[!] Note: kernelpatch.ko is not in $OUT_DIR. It is not included in APatch Manager releases and must be supplied separately."
fi
