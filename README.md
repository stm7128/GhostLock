# GhostLock 4.9 — Xperia XZ3 (801SO) fork

[English](README.md) | [Japanese](README.ja.md)

This repository is a fork of GhostLock 4.9 focused on the **Sony Xperia XZ3
SoftBank 801SO (`akatsuki-sbm`)**, kernel `4.9.186-perf+` / build
`52.1.D.0.382` (aarch64). It adds a temporary-root one-shot via CVE-2026-43499,
KernelPatch/APatch integration, an Android app wrapper (`com.ghostlock.xz3`),
and stability hardening. See the XZ3 section below for status and quick start,
and [`BUILDING.md`](BUILDING.md) for build requirements.

The upstream GhostLock 4.9 engine remains profile-driven: it covers 4.9
(Fire OS 7, arm/arm64) via the `configfs-mm-reclaim-v1` / `ion-phys-v1` paths
and 5.15 (Fire OS 8, arm) via the `tty-ldisc-callgadget-v1` path. `root.sh`
picks the right binary and profile automatically, so one ZIP runs across
devices. Upstream Fire TV profiles and scripts are retained, but the XZ3 port
is the primary focus of this fork.

Upstream project thread:
https://xdaforums.com/t/temp-root-fire-os-7-4-9-amazon-fire-televisions.4812406/

## Credits

- [CyberMeowfia](https://github.com/NebuSec/CyberMeowfia): original IonStack (CVE-2026-43499) exploit
- [Pro-me3us](https://github.com/Pro-me3us): Fire TV firmware URL collection
- [dorl0w](https://xdaforums.com/m/dorl0w.13461530/): original hazel port
- [SweenWolf](https://github.com/sweenwolf): Launcher Manager
- (XDA) Kenneth majors, bibikalka: testing

## Sony Xperia XZ3 (801SO / akatsuki-sbm) port

This tree also contains a port to the Sony Xperia XZ3 SoftBank 801SO
(kernel `4.9.186-perf+`, build `52.1.D.0.382`, aarch64) with:

- temporary-root one-shot via CVE-2026-43499
- KernelPatch 4.9 LKM + APatch Manager / `apd` integration
- Android app wrapper (`com.ghostlock.xz3`) with MD2 Dark UI
- automatic retry, re-run idempotency, OOM/cgroup protection, and a 5× reboot stability test
- APatch setup starts `apd uid-listener` in `u:r:magisk:s0` and restores SELinux to Enforcing

**Status:** temporary root, APatch/KernelPatch load, `/system/bin/kp -c id`
(`uid=0(root) context=u:r:magisk:s0`), and 5/5 continuous reboot tests
(each with 300 s dwell) verified on the 801SO.

**Important:** temporary root only. The bootloader stays locked, and no boot
image or system partition is modified. Root, APatch, and KernelPatch disappear
on reboot, and the KASLR slide changes on each boot.

### Quick start (app)

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File app/build-all.ps1
# Linux/macOS/WSL:
./app/build-all.sh
```

```bash
adb push app/build/XZ3GhostLock-debug.apk /data/local/tmp/XZ3GhostLock.apk
adb shell pm install -r /data/local/tmp/XZ3GhostLock.apk
adb shell am start -n com.ghostlock.xz3/.MainActivity
```

Use **Run One-Shot** in the app. See [`app/README.md`](app/README.md) for build
requirements, options, permissions, UI behavior, and troubleshooting.

### PC-only workflow (no APK installation)

You can run the exploit entirely from a PC via `adb`; installing the APK is optional.

```bash
# Build helper/assets on the PC (choose one)
./app/build-all.sh
# or: powershell.exe -NoProfile -ExecutionPolicy Bypass -File app/build-all.ps1

# Deploy the helper (root-only path)
adb push build/ghostlock64c /data/local/tmp/ghostlock64c
adb shell chmod 755 /data/local/tmp/ghostlock64c
adb shell "timeout -s KILL 130 /data/local/tmp/ghostlock64c --kbase --no-shell"
adb shell /sbin/su -c id
```

For KernelPatch/APatch integration without the app, deploy the generated assets first:

```bash
adb push app/assets/kernelpatch.ko /data/local/tmp/kernelpatch.ko
adb push app/assets/apd /data/local/tmp/apd
adb push app/assets/busybox /data/local/tmp/busybox
adb shell "timeout -s KILL 155 /data/local/tmp/ghostlock64c --kbase --apatch --no-shell"
adb shell /system/bin/kp -c "id; cat /proc/self/attr/current"
```

- No APK is installed; only `adb` and the files pushed to `/data/local/tmp` are used.
- Use device-side `timeout -s KILL` so processes are not left behind if the host connection drops.
- Root/APatch are temporary and disappear on reboot.
- See [`xz3/README.md`](xz3/README.md) for CLI options and notes.

### Screenshots

| Home | One-shot complete |
|---|---|
| <img src="docs/screenshots/xz3-app-main.png" width="280" alt="XZ3 GhostLock home screen"> | <img src="docs/screenshots/xz3-app-done.png" width="280" alt="XZ3 GhostLock one-shot complete log"> |

### Documentation

- [`BUILDING.md`](BUILDING.md) — build dependencies, OS packages, environment variables, build commands
- [`xz3/README.md`](xz3/README.md) — XZ3 port overview, CLI/app usage, build, limitations
- [`xz3/FINDINGS.md`](xz3/FINDINGS.md) — kernel analysis, exploit design, verification results
- [`app/README.md`](app/README.md) — Android app build/run/UI/permissions/troubleshooting
- [`app/kernelpatch/README.md`](app/kernelpatch/README.md) — KernelPatch 4.9 build inputs and patch details
- [`xz3/tools/README.md`](xz3/tools/README.md) — analysis tools
- [`THIRD_PARTY_NOTICES.md`](THIRD_PARTY_NOTICES.md) — third-party binaries and provenance (`app/assets/` is generated/gitignored)
- [`CONTRIBUTING.md`](CONTRIBUTING.md) / [`SECURITY.md`](SECURITY.md) — contribution and security policy
- [`xz3-opt`](https://github.com/stm7128/xz3-opt) — optional companion APatch module with offline WebUI (zram, charging limit, FHD+ toggle, CPU max clock profiles, reversible debloat)

### Repository layout (XZ3-related)

```text
src/                  GhostLock 4.9 engine (+ src/devices/akatsuki.h)
profiles/             Device profile manifests (akatsuki-sbm-52.1.D.0.382.conf)
app/                  Android app, UI resources, build scripts, generated assets
app/kernelpatch/      KernelPatch 4.9 patch, compat headers, XZ3 kernel config
xz3/                  port notes, findings, analysis tools, stability test
THIRD_PARTY_NOTICES.md
```

`xz3/artifacts/` (large kernel/boot analysis files), `build/`, `app/build/`,
signing keys, and runtime logs are gitignored.
