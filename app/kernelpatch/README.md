# XZ3 KernelPatch build inputs

[English](README.md) | [Japanese](README.ja.md)

These files reproduce the XZ3 4.9 `kernelpatch.ko` from KernelPatch 0.13.9
(commit `d4c88d6`).

## Files

| File | Purpose |
|---|---|
| `kp49-xz3.patch` | Local changes relative to KernelPatch `d4c88d6` |
| `compat_4_9/` | 4.9 compatibility headers used by `CONFIG_KP_49_COMPAT=y` |
| `akatsuki-4.9.config` | XZ3 4.9.186-perf+ kernel config used for the LKM build |

## What the patch changes

- OPPO 4.9 device compatibility and `lkm/compat_4_9/` integration
- Remove forced `CONFIG_CONSTRUCTORS` / `CONFIG_FTRACE_MCOUNT_RECORD` so
  `struct module` matches the XZ3 kernel layout (0x380 / exit at 0x300)
- 4.9 read-only page patching via `__set_fixmap(FIX_TEXT_POKE0)` +
  `kimage_voffset` + `flush_icache_range` (instead of `probe_kernel_write`)
- `kp_commit_su()` clears both `TIF_SECCOMP` and `current->seccomp.mode`
  so APatch Manager's libsu root process does not die with SIGSYS on `setgid`
- `sucompat` / supercall / manager adjustments for the 4.9 port

## Prerequisites (WSL/Linux)

- KernelPatch source tree (upstream `d4c88d6`, or already patched)
  ```bash
  git clone https://github.com/bmax121/KernelPatch.git ~/KernelPatch
  git -C ~/KernelPatch checkout d4c88d6
  ```
- XZ3 4.9 kernel tree (`sjllls/android_kernel_sony_sdm845`, branch `stock-import`)
  ```bash
  git clone -b stock-import https://github.com/sjllls/android_kernel_sony_sdm845.git ~/sjllls-stock-import
  ```
- Build tools: `aarch64-linux-gnu-gcc`, `make`, `flex`, `bison`, `bc`, `libelf-dev`, `git`

## Build

```bash
./app/build-kernelpatch.sh
```

The script:
1. Applies `kp49-xz3.patch` if it is not already applied (reverse-checks first)
2. Copies `compat_4_9/` into `$KP_DIR/lkm/compat_4_9/`
3. Installs `akatsuki-4.9.config` if `$KERNEL_DIR/.config` is missing and runs
   `olddefconfig` / `modules_prepare` as needed
4. Runs:
   ```bash
   make -C "$KERNEL_DIR" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
     M="$KP_DIR/lkm" src="$KP_DIR/lkm" \
     CONFIG_KP_LKM=m CONFIG_KP_49_COMPAT=y modules
   ```
5. Copies `$KP_DIR/lkm/kernelpatch.ko` to `app/assets/kernelpatch.ko` (gitignored output)

Environment overrides: `KP_DIR`, `KERNEL_DIR`, `CROSS_COMPILE`, `OUT`.
If `KP_DIR` / `KERNEL_DIR` are unset, the script searches common locations
(current directory, `$HOME/src`, `$HOME`, `$HOME/ghostlock-kernel`, etc.).

## Expected result

- vermagic: `4.9.186-perf+ SMP preempt mod_unload modversions aarch64`
- `/proc/modules` shows `kernelpatch ... Live`
- APatch Manager reports `KernelPatch 0.13.9`
- `/system/bin/kp -c id` returns `uid=0(root) context=u:r:magisk:s0`

## Troubleshooting

- **Patch conflict**: `$KP_DIR` must be upstream `d4c88d6` or the already-patched
  tree. Check with `git -C "$KP_DIR" status`.
- **Missing symbols / module load failure**: verify the kernel tree `.config`
  matches `akatsuki-4.9.config` and that `modules_prepare` completed.
- **APatch Manager root process crashes with SIGSYS**: make sure the built
  `kernelpatch.ko` includes the `kp_commit_su()` seccomp fix from this patch.
