# Sony Xperia XZ3 (SoftBank 801SO / akatsuki-sbm) — GhostLock 4.9 port

[English](README.md) | [日本語](README.ja.md)

CVE-2026-43499 を利用した **一時root** と、KernelPatch / APatch / Androidアプリへの統合を行うための解析・移植ディレクトリです。

## 対象と状態

| 項目 | 値 |
|---|---|
| デバイス | Sony Xperia XZ3 SoftBank 801SO (`akatsuki-sbm`) |
| build | `52.1.D.0.382` |
| kernel | `4.9.186-perf+` / aarch64 |
| root | 一時root（再起動で消える） |
| bootloader | locked（boot image / system partitionは変更しない） |
| KASLR | 有効。起動ごとにスライドが変化 |
| APatch | KernelPatch LKM + `apd` + APatch Manager を統合 |
| アプリ | `com.ghostlock.xz3`（[`../app/`](../app/README.ja.md)） |
| 安定性検証 | 5回連続再起動テスト（各300秒滞在監視）で 5/5 合格 |

詳細な解析・設計・検証結果は [`FINDINGS.ja.md`](FINDINGS.ja.md) を参照してください。

## クイックスタート

### 1. Androidアプリを使う（推奨）

ビルド:
```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File app/build-all.ps1
```

インストール:
```bash
adb push app/build/XZ3GhostLock-debug.apk /data/local/tmp/XZ3GhostLock.apk
adb shell pm install -r /data/local/tmp/XZ3GhostLock.apk
adb shell am start -n com.ghostlock.xz3/.MainActivity
```

アプリで **Run One-Shot** を押します。詳細・オプション・トラブルシュートは
[`../app/README.ja.md`](../app/README.ja.md) を参照してください。

### 2. CLIヘルパーでroot取得（APKインストール不要）

この手順はPCから `adb` だけで実行でき、Androidアプリのインストールは不要です。

ネイティブヘルパーのみビルド:
```bash
./app/build-native.sh
# または
make NDK=/path/to/android-ndk compat
```

配置:
```bash
adb push build/ghostlock64c /data/local/tmp/ghostlock64c
adb shell chmod 755 /data/local/tmp/ghostlock64c
```

ワンショットroot（GhostLock rootデーモンあり）:
```bash
adb shell "timeout -s KILL 130 /data/local/tmp/ghostlock64c --kbase --no-shell"
```

成功確認:
```bash
adb shell /sbin/su -c id
# uid=0(root) ...
```

### 3. CLIでAPatch / KernelPatch まで統合

`build-all.ps1` で生成したassetsを配置して実行します。

```bash
adb push app/assets/kernelpatch.ko /data/local/tmp/kernelpatch.ko
adb push app/assets/apd /data/local/tmp/apd
adb push app/assets/busybox /data/local/tmp/busybox
adb push build/ghostlock64c /data/local/tmp/ghostlock64c
adb shell chmod 755 /data/local/tmp/ghostlock64c

adb shell "timeout -s KILL 155 /data/local/tmp/ghostlock64c --kbase --apatch --no-shell"
```

成功確認:
```bash
adb shell /system/bin/kp -c "id; cat /proc/self/attr/current"
# uid=0(root) ... context=u:r:magisk:s0
```

`--apatch` 成功時はGhostLock rootデーモンを残さず、`apd uid-listener` を `u:r:magisk:s0` で起動し、
`ashmem_misc.fops` を実FSへ復元したうえでSELinuxをEnforcingへ戻して終了します。
APatch失敗時もfopsとEnforcingを復元して `exit=7` になります（fops復元失敗時のみPermissiveのデーモン保持へフォールバック）。

## ビルド

### 統合ビルド（Windows PowerShell + WSL、または Linux/macOS/WSL シェル）

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File app/build-all.ps1
```

```bash
./app/build-all.sh
```

依存関係の詳細・OS別パッケージ例は [`../BUILDING.ja.md`](../BUILDING.ja.md) を参照してください。

処理:
1. `app/fetch-apatch.ps1` — APatch APK / `apd` / `busybox`
2. `app/build-native.sh` — `libghostlock.so`（`ghostlock64c`）
3. `app/build-kernelpatch.sh` — `kernelpatch.ko`
4. `app/build.ps1` — APKビルド・署名・検証

前提:
- Windows: Android SDK（`ANDROID_SDK_ROOT` / `ANDROID_HOME` または既定のAppData SDK）、JDK（`JAVA_HOME` またはAndroid Studio JBR）
- WSL/Linux: Android NDK、`aarch64-linux-gnu-gcc`、`make`、`flex`、`bison`、`bc`、`libelf-dev`、`git`
- KernelPatchソース（上流 `0.13.9` / `d4c88d6`）
- XZ3 4.9.186カーネルツリー（`sjllls/android_kernel_sony_sdm845` の `stock-import`）

NDK / KernelPatch / カーネルツリーは一般的な候補パスを自動探索します。
明示指定する場合は `NDK`、`KP_DIR`、`KERNEL_DIR` を設定してください。

### KernelPatch 4.9 LKMのビルド

`app/kernelpatch/` に以下を同梱しています:
- `kp49-xz3.patch` — KernelPatch `d4c88d6` からのローカル差分
  （OPPO 4.9互換、fixmap ROページ書き込み、moduleレイアウト、`kp_commit_su()` seccomp解除）
- `compat_4_9/` — 4.9互換ヘッダ
- `akatsuki-4.9.config` — XZ3実機 `.config`

個別ビルド:
```bash
./app/build-kernelpatch.sh
```

主な内容:
- `__set_fixmap(FIX_TEXT_POKE0)` + `kimage_voffset` + `flush_icache_range` による読み取り専用ページ書き込み
- `struct module` レイアウトをXZ3実機（0x380 / exit@0x300）に一致
- `kp_commit_su()` で `TIF_SECCOMP` と `seccomp.mode` を両方解除

### ネイティブヘルパー

```bash
./app/build-native.sh
```
`build/ghostlock64c` をビルドし、`app/native/armeabi-v7a/libghostlock.so` へコピーします。

## CLIオプション

```text
ghostlock64c [--no-shell] [--kbase] [--apatch] [--leak-only] [--slide 0x...]
```

| オプション | 説明 |
|---|---|
| `--kbase` | KASLRリーク（隔離子プロセス＋pgd hijack）を行い、`--slide` 付きで自分自身を再実行 |
| `--slide <val>` | 取得済みKASLRスライドを指定 |
| `--leak-only` | KASLRスライドの取得のみ |
| `--apatch` | root後に `kernelpatch.ko` ロード、`apd` 配置、sepolicy適用、`uid-listener` 起動 |
| `--no-shell` | rootシェルを開かず終了（デーモンは残る。`--apatch` 成功時はデーモンなし） |
| `--check` | プロファイル一致確認のみ |
| `--profiles` | コンパイル済みプロファイル一覧 |

APatch用の内部環境変数（通常はアプリが設定）:
- `GHOSTLOCK_KPATCH`（既定 `/data/local/tmp/kernelpatch.ko`）
- `GHOSTLOCK_APD`（既定 `/data/local/tmp/apd`）
- `GHOSTLOCK_BUSYBOX`（既定 `/data/local/tmp/busybox`）

その他の診断用環境変数は削除済みです。

## テスト

### 連続再起動テスト

```bash
ITERATIONS=5 DWELL=300 ./xz3/stability-test.sh
```

- 再起動 → boot完了待ち → アプリautorun → `exit=0` 確認 →
  `/system/bin/kp -c id` / `kernelpatch` / `apd` oom確認 → 指定秒数の滞在監視
- adbが手元にある場合はそのまま実行
- 別ホスト経由:
  ```bash
  HOST=user@host SSH_BIN=ssh SERIAL=<serial> ITERATIONS=5 DWELL=300 ./xz3/stability-test.sh
  ```
- 結果は `xz3/stability-results-YYYYMMDD-HHMMSS.log`（gitignore対象）

検証済み結果:
- 5回連続再起動テスト: 5/5合格（全回 `exit=0`、滞在中の再起動なし）
- KASLRスライドが起動ごとに変化することを確認

### その他の確認

```bash
# プロファイル一致のみ
adb shell "/data/local/tmp/ghostlock64c --check"

# KASLRスライドのみ
adb shell "timeout -s KILL 105 /data/local/tmp/ghostlock64c --kbase --leak-only"
```

## ディレクトリ構成

```text
xz3/
├── README.md                 # このファイル
├── FINDINGS.md               # 技術的知見・最終設計・検証結果
├── stability-test.sh         # 再起動→ワンショット→滞在監視の連続テスト
├── stability-results-*.log   # 実行ログ（gitignore対象）
├── .gitignore                # artifacts/tools/bin/ログなど生成物を除外
├── tools/                    # 解析・検証用の小さなC/Python/シェル
│   ├── README.md
│   ├── device-check.sh
│   ├── disasm.py / layout.py / tasks_off.py / dtb.py
│   └── prefetch_map.c
└── artifacts/                # 大きい解析用ファイル（gitignore対象）
    ├── boot/
    │   ├── boot_X-FLASH-ALL-B6B5.sin
    │   ├── boot.cms / appended.dtb / dtbs/
    └── kernel/
        ├── vmlinux.elf       # kallsyms復元済み
        ├── kallsyms.json     # 148,586シンボル
        └── kernel.config     # IKCONFIG抽出
```

`artifacts/` はサイズが大きいためGit管理外です。`boot_X-FLASH-ALL-B6B5.sin` から再生成可能です。

## プロファイル

- コンパイル済みXZ3プロファイルは `src/devices/akatsuki.h` です。
- 同じ内容のプロファイル定義を
  [`../profiles/akatsuki-sbm-52.1.D.0.382.conf`](../profiles/akatsuki-sbm-52.1.D.0.382.conf) に置いています。

## 実装側の変更点

エンジン本体は `src/` にあります。主な追加・修正:

- `src/devices/akatsuki.h`: XZ3プロファイル（`gl_profiles.c` に登録）
- `src/gl_profile.h`: `task_usage_off`、`task_pid_off`、`task_seccomp_off`、`exploit.dmap_leak`、
  `stamp_method` / `stamp_offset` / `lock_no_owner`
- `src/gl_root.c`: `--kbase` / `--slide` / `--leak-only`、pgd hijack、dmap対応、ワンショットexec、
  APatch統合、kbase自動リトライ、root cgroup移動、seccompクリア、fops復元
- `src/gl_reclaim.h`: 252GB線形マップ窓、compatスタンプ、owner=0対応、プローブ数32768、
  広域ブルートフォースの高速失敗
- `src/gl_slide.h`: スライド範囲緩和（2MB境界）
- `src/gl_arch.h`: `MM_OBJS_MAX`、`g_dmap_mode`、`STAMP_COMPAT`
- `src/gl_shell.c`: listenerの `SOCK_CLOEXEC` 化

## APatch / KernelPatch 統合

- `ghostlock64c --kbase --apatch --no-shell` で、KASLRリーク→root→
  `kernelpatch.ko` ロード→`apd sepolicy --magisk --live`→`apd uid-listener` までワンショット実行可能
- KernelPatch LKM は `sjllls/android_kernel_sony_sdm845` の `stock-import`（4.9.186）＋
  XZ3の抽出 `.config`＋4.9互換パッチ＋fixmap書き込み修正＋seccomp修正でビルド
- APatch Manager は `me.bmax.apatch`、`/system/bin/kp -c id` で
  `uid=0(root), context=u:r:magisk:s0` を確認
- APatchモジュール用に `busybox` を `/data/adb/ap/bin/busybox` へ自動配置
- Androidアプリは [`../app/`](../app/README.ja.md) を参照

## 既知の注意点・制限

- 一時rootのみ。再起動でroot/APatch/KernelPatchは消え、KASLRスライドも変わる
- bootloader unlock、boot image / system partition改変は行わない
- ワンショットのKASLR子プロセスとリーク用子プロセスBは、再起動まで待機したまま残る
- 端末側の `timeout -s KILL` を使わずホスト側で `ssh` を切ると、端末側プロセスが残ることがある
- `pm disable com.amazon...` はXZ3向けパッケージではないため未適用だが、root取得には影響しない
- 診断用の環境変数は削除済み。通常はプロファイル（`src/devices/akatsuki.h`）の値を使用
- テストログや `artifacts/` は端末固有情報を含む場合があるため、公開リポジトリへコミットしない
- 所有端末または許可を得た端末でのみ使用すること

## トラブルシュート

### `adb devices` に端末が出ない / `authorizing` のまま
端末の画面ロックを解除し、USBデバッグの許可ダイアログを承認してください。
`lsusb` で `0fce:51ff` の場合はMTPモードのため、USBデバッグを有効化してください。

### ワンショットが途中で止まる / 再起動する
端末を再起動してから再実行してください。アプリ経由ではkbase失敗時に自動リトライされます。
連続テストで再現する場合は `xz3/stability-test.sh` のログを確認してください。

### `/system/bin/kp` が見つからない
`kernelpatch.ko` のロードに失敗しているか、APatchセットアップ前です。
`--apatch` 実行時のログで `apatch: kernelpatch module loaded` と `/system/bin/kp ready` を確認してください。

### APatch Managerのrootプロセスが落ちる
本リポジトリのKernelPatch LKM（`kp_commit_su()` でseccomp解除）を使用してください。
古い `kernelpatch.ko` では `me.bmax.apatch:root:0` が `setgid` でSIGSYSになる場合があります。

## 関連ドキュメント

- [`../README.ja.md`](../README.ja.md) — リポジトリ全体
- [`../BUILDING.ja.md`](../BUILDING.ja.md) — ビルド依存関係とコマンド
- [`../app/README.ja.md`](../app/README.ja.md) — アプリのビルド・実行・UI・トラブルシュート
- [`FINDINGS.ja.md`](FINDINGS.ja.md) — 技術的知見・解析・検証結果
- [`../THIRD_PARTY_NOTICES.ja.md`](../THIRD_PARTY_NOTICES.ja.md) — 第三者バイナリの来歴
- [`tools/README.ja.md`](tools/README.ja.md) — 解析ツール
