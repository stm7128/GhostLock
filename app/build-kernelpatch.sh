#!/usr/bin/env bash
# Build the XZ3 4.9 kernelpatch.ko LKM and install it into the app assets.
#
# Prerequisites (WSL/Linux):
#   - KernelPatch source (upstream 0.13.9 / d4c88d6 or already patched)
#   - XZ3 4.9.186 kernel tree
#       git clone -b stock-import https://github.com/sjllls/android_kernel_sony_sdm845.git
#   - aarch64-linux-gnu-gcc, make, flex, bison, bc, libelf-dev
#
# Set KP_DIR / KERNEL_DIR to override the automatic candidate search.
set -euo pipefail

ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
CROSS_COMPILE="${CROSS_COMPILE:-aarch64-linux-gnu-}"
OUT="${OUT:-$ROOT_DIR/app/assets/kernelpatch.ko}"

PATCH="$ROOT_DIR/app/kernelpatch/kp49-xz3.patch"
COMPAT="$ROOT_DIR/app/kernelpatch/compat_4_9"
CONFIG="$ROOT_DIR/app/kernelpatch/akatsuki-4.9.config"

is_kp_dir() {
    [ -n "${1:-}" ] && [ -f "$1/lkm/Kbuild" ]
}

is_kernel_dir() {
    [ -n "${1:-}" ] && [ -f "$1/Makefile" ] && [ -d "$1/arch/arm64" ]
}

find_kp_dir() {
    local candidate
    if [ -n "${KP_DIR:-}" ]; then
        if is_kp_dir "$KP_DIR"; then
            printf '%s\n' "$KP_DIR"
            return 0
        fi
        echo "[!] KP_DIR is set but is not a KernelPatch tree: $KP_DIR" >&2
        return 1
    fi
    for candidate in "$ROOT_DIR/third_party/KernelPatch" "$ROOT_DIR/.cache/KernelPatch" \
                     "$PWD/KernelPatch" "$HOME/KernelPatch" "$HOME/src/KernelPatch" \
                     "$HOME/git/KernelPatch" "$HOME/ghostlock-kernel/KernelPatch" \
                     "$HOME"/*/KernelPatch; do
        if is_kp_dir "$candidate"; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 1
}

find_kernel_dir() {
    local candidate
    if [ -n "${KERNEL_DIR:-}" ]; then
        if is_kernel_dir "$KERNEL_DIR"; then
            printf '%s\n' "$KERNEL_DIR"
            return 0
        fi
        echo "[!] KERNEL_DIR is set but is not an arm64 kernel tree: $KERNEL_DIR" >&2
        return 1
    fi
    for candidate in "$ROOT_DIR/third_party/android_kernel_sony_sdm845" \
                     "$ROOT_DIR/.cache/android_kernel_sony_sdm845" \
                     "$PWD/sjllls-stock-import" "$PWD/android_kernel_sony_sdm845" \
                     "$HOME/sjllls-stock-import" "$HOME/android_kernel_sony_sdm845" \
                     "$HOME/src/sjllls-stock-import" "$HOME/src/android_kernel_sony_sdm845" \
                     "$HOME/ghostlock-kernel/sjllls-stock-import" \
                     "$HOME"/*/sjllls-stock-import "$HOME"/*/android_kernel_sony_sdm845; do
        if is_kernel_dir "$candidate"; then
            printf '%s\n' "$candidate"
            return 0
        fi
    done
    return 1
}

if ! KP_DIR="$(find_kp_dir)"; then
    echo "[!] KernelPatch source not found." >&2
    echo "    git clone https://github.com/bmax121/KernelPatch.git <dir>" >&2
    echo "    git -C <dir> checkout d4c88d6" >&2
    echo "    Then set KP_DIR=<dir> or place it in one of the searched locations." >&2
    exit 1
fi
if ! KERNEL_DIR="$(find_kernel_dir)"; then
    echo "[!] XZ3 kernel tree not found." >&2
    echo "    git clone -b stock-import https://github.com/sjllls/android_kernel_sony_sdm845.git <dir>" >&2
    echo "    Then set KERNEL_DIR=<dir> or place it in one of the searched locations." >&2
    exit 1
fi
echo "[*] KernelPatch: $KP_DIR"
echo "[*] Kernel tree: $KERNEL_DIR"

if ! command -v git >/dev/null 2>&1; then
    echo "[!] git is required to check/apply the KernelPatch patch" >&2
    exit 1
fi

if git -C "$KP_DIR" apply --reverse --check "$PATCH" >/dev/null 2>&1; then
    echo "[*] KernelPatch 4.9 patch already applied"
elif git -C "$KP_DIR" apply --check "$PATCH" >/dev/null 2>&1; then
    echo "[*] Applying KernelPatch 4.9 patch..."
    git -C "$KP_DIR" apply "$PATCH"
else
    echo "[!] $KP_DIR has conflicting modifications; expected upstream d4c88d6 or the patched tree." >&2
    exit 1
fi

mkdir -p "$KP_DIR/lkm/compat_4_9"
cp -a "$COMPAT/." "$KP_DIR/lkm/compat_4_9/"

if [ ! -f "$KERNEL_DIR/.config" ]; then
    echo "[*] Installing XZ3 4.9 config into $KERNEL_DIR/.config"
    cp "$CONFIG" "$KERNEL_DIR/.config"
    make -C "$KERNEL_DIR" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" olddefconfig
fi
if [ ! -f "$KERNEL_DIR/include/generated/autoconf.h" ]; then
    echo "[*] Preparing kernel build tree (modules_prepare)"
    make -C "$KERNEL_DIR" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" modules_prepare
fi

echo "[*] Building kernelpatch.ko..."
make -C "$KERNEL_DIR" ARCH=arm64 CROSS_COMPILE="$CROSS_COMPILE" \
    M="$KP_DIR/lkm" src="$KP_DIR/lkm" \
    CONFIG_KP_LKM=m CONFIG_KP_49_COMPAT=y modules

KO="$KP_DIR/lkm/kernelpatch.ko"
if [ ! -f "$KO" ]; then
    echo "[!] build output missing: $KO" >&2
    exit 1
fi

mkdir -p "$(dirname "$OUT")"
cp "$KO" "$OUT"
echo "[+] kernelpatch module installed: $OUT"
if command -v sha256sum >/dev/null 2>&1; then
    sha256sum "$OUT"
else
    shasum -a 256 "$OUT"
fi
