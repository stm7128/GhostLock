# XZ3 KernelPatch ビルド入力

KernelPatch 0.13.9（commit `d4c88d6`）から XZ3 4.9用 `kernelpatch.ko` を再現するためのファイルです。

[English](README.md) | [日本語](README.ja.md)

## ファイル

| ファイル | 用途 |
|---|---|
| `kp49-xz3.patch` | KernelPatch `d4c88d6` からのローカル差分 |
| `compat_4_9/` | `CONFIG_KP_49_COMPAT=y` で使う4.9互換ヘッダ |
| `akatsuki-4.9.config` | LKMビルドに使用したXZ3 4.9.186-perf+カーネルconfig |

## パッチの主な変更点

- OPPO 4.9デバイス互換と `lkm/compat_4_9/` の統合
- `CONFIG_CONSTRUCTORS` / `CONFIG_FTRACE_MCOUNT_RECORD` の強制を外し、
  `struct module` をXZ3カーネルのレイアウト（0x380 / exit@0x300）に一致
- `probe_kernel_write` の代わりに `__set_fixmap(FIX_TEXT_POKE0)` +
  `kimage_voffset` + `flush_icache_range` で読み取り専用ページを書き換え
- `kp_commit_su()` で `TIF_SECCOMP` と `current->seccomp.mode` の両方を解除し、
  APatch Managerのlibsu rootプロセスが `setgid` でSIGSYSにならないようにする
- 4.9移植向けの `sucompat` / supercall / manager 調整

## 前提（WSL/Linux）

- KernelPatchソースツリー（上流 `d4c88d6` または適用済み）
  ```bash
  git clone https://github.com/bmax121/KernelPatch.git ~/KernelPatch
  git -C ~/KernelPatch checkout d4c88d6
  ```
- XZ3 4.9カーネルツリー（`sjllls/android_kernel_sony_sdm845` の `stock-import`）
  ```bash
  git clone -b stock-import https://github.com/sjllls/android_kernel_sony_sdm845.git ~/sjllls-stock-import
  ```
- ビルドツール: `aarch64-linux-gnu-gcc`、`make`、`flex`、`bison`、`bc`、`libelf-dev`、`git`

## ビルド

```bash
./app/build-kernelpatch.sh
```

スクリプトの処理:
1. 未適用なら `kp49-xz3.patch` を適用（先にreverse-check）
2. `compat_4_9/` を `$KP_DIR/lkm/compat_4_9/` へコピー
3. `$KERNEL_DIR/.config` が無ければ `akatsuki-4.9.config` を配置し、
   必要に応じて `olddefconfig` / `modules_prepare` を実行
4. 以下を実行:
   ```bash
   make -C "$KERNEL_DIR" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
     M="$KP_DIR/lkm" src="$KP_DIR/lkm" \
     CONFIG_KP_LKM=m CONFIG_KP_49_COMPAT=y modules
   ```
5. `$KP_DIR/lkm/kernelpatch.ko` を `app/assets/kernelpatch.ko` へコピー（gitignore対象の生成物）

環境変数: `KP_DIR`、`KERNEL_DIR`、`CROSS_COMPILE`、`OUT`。
`KP_DIR` / `KERNEL_DIR` 未指定時は一般的な候補パス（カレントディレクトリ、
`$HOME/src`、`$HOME`、`$HOME/ghostlock-kernel` など）を探索します。

## 期待される結果

- vermagic: `4.9.186-perf+ SMP preempt mod_unload modversions aarch64`
- `/proc/modules` に `kernelpatch ... Live` が表示される
- APatch Managerが `KernelPatch 0.13.9` を認識する
- `/system/bin/kp -c id` が `uid=0(root) context=u:r:magisk:s0` を返す

## トラブルシュート

- **パッチ競合**: `$KP_DIR` は上流 `d4c88d6` または適用済みツリーである必要があります。
  `git -C "$KP_DIR" status` で確認してください。
- **シンボル不足 / モジュールロード失敗**: カーネルツリーの `.config` が
  `akatsuki-4.9.config` と一致しているか、`modules_prepare` が完了したか確認してください。
- **APatch ManagerのrootプロセスがSIGSYSで落ちる**: ビルドした `kernelpatch.ko` に
  このパッチの `kp_commit_su()` seccomp修正が含まれているか確認してください。
