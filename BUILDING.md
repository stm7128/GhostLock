# Building GhostLock XZ3 (app + helper + KernelPatch)

[English](BUILDING.md) | [Japanese](BUILDING.ja.md)

This document lists build dependencies, environment variables, and build commands for the XZ3
port. For usage and runtime details, see [`app/README.md`](app/README.md),
[`xz3/README.md`](xz3/README.md), and [`app/kernelpatch/README.md`](app/kernelpatch/README.md).

## Build paths

| Environment | Unified build | APK only | APatch fetch | Native helper | KernelPatch |
|---|---|---|---|---|---|
| Windows PowerShell + WSL | `app/build-all.ps1` | `app/build.ps1` | `app/fetch-apatch.ps1` | `app/build-native.sh` (WSL) | `app/build-kernelpatch.sh` (WSL) |
| Linux / macOS / WSL (Linux SDK) | `app/build-all.sh` | `app/build-apk.sh` | `app/fetch-apatch.sh` | `app/build-native.sh` | `app/build-kernelpatch.sh` |

Notes:
- `build-apk.sh` requires **Linux/macOS Android SDK binaries** (`aapt2`, `d8`, `zipalign`, `apksigner`).
  If you are on Windows with a Windows Android SDK, use `build.ps1` (or `build-all.ps1`) instead.
- `build-all.ps1` runs `build-native.sh` and `build-kernelpatch.sh` through `wsl.exe`.
- `build-all.sh` runs entirely in the shell and can be used from WSL/Linux/macOS.

## Dependency matrix

| Component | Required tools / packages | Notes |
|---|---|---|
| APK build (Windows) | PowerShell 5+, JDK 17+ (`javac`, `jar`, `keytool`), Android SDK `build-tools` + `platforms/android-36` | Uses `.NET` `System.IO.Compression` to add `classes.dex` and native lib |
| APK build (Linux/macOS) | Bash 4+, JDK 17+ (`javac`, `jar`, `keytool`), Android SDK `build-tools` + `platforms/android-36`, `python3` | Python `zipfile` adds `classes.dex` and native lib |
| APatch fetch (Windows) | PowerShell 5+ (with `Invoke-RestMethod` / `Invoke-WebRequest`) | Network access to GitHub API/releases |
| APatch fetch (Linux/macOS) | Bash, `curl` or `wget`, `python3` | Network access to GitHub API/releases |
| Native helper | Android NDK (r27d recommended), GNU `make`, Bash | Makefile uses NDK's `clang`; no system cross compiler needed |
| KernelPatch LKM | KernelPatch source, XZ3 4.9.186 kernel tree, `aarch64-linux-gnu-gcc`, `make`, `flex`, `bison`, `bc`, `libelf-dev`, `git`, Bash | `akatsuki-4.9.config` is provided in `app/kernelpatch/` |
| Device deploy / tests | `adb` (Android platform-tools), USB debugging enabled | Optional `ssh` if driving a device from another host |

Recommended versions:
- Android SDK: `build-tools;37.0.0`, `platforms;android-36`
- JDK: 17 or newer (Android Studio JBR is fine)
- Android NDK: r27d (`android-ndk-r27d`)
- KernelPatch: 0.13.9 (`d4c88d6`)
- XZ3 kernel tree: `sjllls/android_kernel_sony_sdm845`, branch `stock-import` (4.9.186)
- APatch release tag: `11282` (or `--use-latest` / `-UseLatest`)

## OS package examples

### Debian / Ubuntu (WSL or Linux)

```bash
sudo apt-get update
sudo apt-get install -y \
  build-essential make git curl wget python3 unzip \
  openjdk-17-jdk \
  gcc-aarch64-linux-gnu flex bison bc libelf-dev libssl-dev
```

- `openjdk-17-jdk` is only one option; you can use Android Studio's JBR or another JDK 17+.
- `libssl-dev` is not always required for module builds, but avoids missing OpenSSL headers on some kernel trees.
- Install the Android SDK/NDK separately (see below).

### Fedora / RHEL-like (example)

```bash
sudo dnf install -y make git curl wget python3 unzip java-17-openjdk-devel \
  gcc-aarch64-linux-gnu flex bison bc elfutils-libelf-devel openssl-devel
```

### macOS (helper/APK only)

```bash
brew install python3 openjdk make
```

KernelPatch cross-compilation is best done on Linux/WSL; on macOS you need an
`aarch64-linux-gnu-` cross toolchain (for example from a cross-toolchain distribution) and a Linux
kernel tree.

## Android SDK / NDK setup

Set `ANDROID_SDK_ROOT` (or `ANDROID_HOME`) to an SDK containing:

- `build-tools/37.0.0` (`aapt2`, `d8`, `zipalign`, `apksigner`)
- `platforms/android-36/android.jar`
- `platform-tools/adb` (for device deployment/tests)
- NDK: either under `$ANDROID_SDK_ROOT/ndk/<version>` or a standalone NDK directory

Example with `sdkmanager`:

```bash
sdkmanager "platform-tools" "platforms;android-36" "build-tools;37.0.0"
# Optional if using SDK-managed NDK:
sdkmanager "ndk;27.0.12077973"
```

`build.ps1` / `build-apk.sh` prefer `build-tools/37.0.0` and `platforms/android-36`,
and fall back to the newest installed version when `ANDROID_BUILD_TOOLS` / `ANDROID_PLATFORM`
are not explicitly set.

## KernelPatch and kernel tree setup

```bash
git clone https://github.com/bmax121/KernelPatch.git ~/KernelPatch
git -C ~/KernelPatch checkout d4c88d6

git clone -b stock-import https://github.com/sjllls/android_kernel_sony_sdm845.git ~/sjllls-stock-import
```

`app/build-kernelpatch.sh` applies `app/kernelpatch/kp49-xz3.patch` if needed, copies
`app/kernelpatch/compat_4_9/`, installs `akatsuki-4.9.config` when the kernel tree has no `.config`,
and builds with `CONFIG_KP_LKM=m CONFIG_KP_49_COMPAT=y`.

The kernel tree and KernelPatch source are auto-discovered from common locations. If they are
elsewhere, set `KERNEL_DIR` and `KP_DIR`.

## Environment variables

| Variable | Used by | Description |
|---|---|---|
| `ANDROID_SDK_ROOT` / `ANDROID_HOME` | APK builds | Android SDK path |
| `ANDROID_BUILD_TOOLS` | APK builds | Build-tools version (default `37.0.0`) |
| `ANDROID_PLATFORM` | APK builds | Platform directory name (default `android-36`) |
| `JAVA_HOME` | APK builds, `d8`/`apksigner` | JDK 17+ path |
| `NDK` / `ANDROID_NDK_HOME` / `ANDROID_NDK_ROOT` | `build-native.sh` | Android NDK path |
| `KP_DIR` | `build-kernelpatch.sh` | KernelPatch source path |
| `KERNEL_DIR` | `build-kernelpatch.sh` | XZ3 kernel tree path |
| `CROSS_COMPILE` | `build-kernelpatch.sh` | Cross prefix (default `aarch64-linux-gnu-`) |
| `OUT` / `OUT_DIR` | helper/KernelPatch scripts | Output file/directory override |
| `APATCH_TAG` / `--tag` / `-ApatchTag` | APatch fetch | APatch release tag (default `11282`) |
| `USE_LATEST` / `--use-latest` / `-UseLatest` | APatch fetch | Use latest release |
| `FORCE` / `--force` / `-ForceApatch` | APatch fetch | Re-download assets |
| `EXPECTED_SHA256` / `--expected-sha256` | APatch fetch | Verify downloaded APK hash |
| `APK`, `ITERATIONS`, `DWELL`, `HOST`, `SSH_BIN`, `SERIAL` | `xz3/stability-test.sh` | Test parameters/remote host |

## Build commands

### Windows PowerShell + WSL

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File app/build-all.ps1
```

Options: `-SkipApatch`, `-SkipNative`, `-SkipKernelPatch`, `-ForceApatch`, `-ApatchTag 11282`,
`-Ndk <path>`, `-KernelDir <path>`, `-KpDir <path>`.

### Linux / macOS / WSL (Linux SDK)

```bash
./app/build-all.sh
```

Options: `--skip-apatch`, `--skip-native`, `--skip-kernelpatch`, `--force-apatch`,
`--apatch-tag 11282`, `--ndk <path>`, `--kernel-dir <path>`, `--kp-dir <path>`.

### Individual steps

```bash
# APatch APK / apd / busybox
powershell.exe -File app/fetch-apatch.ps1        # Windows
./app/fetch-apatch.sh                             # Linux/macOS

# Native helper -> app/native/armeabi-v7a/libghostlock.so
./app/build-native.sh

# KernelPatch -> app/assets/kernelpatch.ko
./app/build-kernelpatch.sh

# APK -> app/build/XZ3GhostLock-debug.apk
powershell.exe -File app/build.ps1                # Windows
./app/build-apk.sh                                # Linux/macOS
```

## Build outputs

| Output | Path |
|---|---|
| Android APK (debug-signed) | `app/build/XZ3GhostLock-debug.apk` |
| Native helper | `app/native/armeabi-v7a/libghostlock.so` |
| KernelPatch LKM | `app/assets/kernelpatch.ko` |
| APatch Manager / apd / busybox | `app/assets/APatch.apk`, `app/assets/apd`, `app/assets/busybox` |
| Local signing key (gitignored) | `app/debug.keystore` |

`app/assets/` and `app/native/` are gitignored: a fresh clone does not contain APatch/KernelPatch
binaries or `libghostlock.so`. Run `fetch-apatch.*`, `build-native.sh`, and `build-kernelpatch.sh`
(or `build-all.*`) before `build.ps1` / `build-apk.sh`.

## Verification checklist

```bash
# APK signature verification
"$ANDROID_SDK_ROOT/build-tools/37.0.0/apksigner" verify --verbose app/build/XZ3GhostLock-debug.apk
# or on Windows:
app\build\...\apksigner.bat verify --verbose app\build\XZ3GhostLock-debug.apk

# File hashes
sha256sum app/native/armeabi-v7a/libghostlock.so app/assets/kernelpatch.ko
```

On-device verification:
```bash
adb shell /system/bin/kp -c "id; cat /proc/self/attr/current"
# uid=0(root) ... context=u:r:magisk:s0

ITERATIONS=5 DWELL=300 ./xz3/stability-test.sh
```

## Troubleshooting

- **Android SDK / build-tools / platform not found**: set `ANDROID_SDK_ROOT` (or `ANDROID_HOME`)
  and optionally `ANDROID_BUILD_TOOLS` / `ANDROID_PLATFORM`.
- **Linux script fails with `.exe` or Windows path errors**: `build-apk.sh` expects a Linux/macOS
  Android SDK. On WSL with a Windows SDK, use `powershell.exe -File app/build.ps1` or `app/build-all.ps1`.
- **NDK not found**: set `NDK` / `ANDROID_NDK_HOME` / `ANDROID_NDK_ROOT`.
- **KernelPatch / kernel tree not found**: set `KP_DIR` / `KERNEL_DIR`.
- **KernelPatch patch conflict**: use KernelPatch `d4c88d6` or an already-patched tree.
- **APatch download fails**: check network access to `api.github.com` and `github.com`;
  `fetch-apatch.sh` requires `curl` or `wget` and `python3`.
- **Signature mismatch on update**: keep the same `app/debug.keystore`, or uninstall the app once.
