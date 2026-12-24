# XZ3 GhostLock app

[English](README.md) | [日本語](README.ja.md)

Sony Xperia XZ3 (SoftBank 801SO / `akatsuki-sbm`) 用の一時root + APatch ローダーアプリです。

- パッケージ名: `com.ghostlock.xz3`
- 対象: `801SO` / build `52.1.D.0.382` / kernel `4.9.186-perf+` / aarch64
- 一時rootのみ（bootloaderはロックされたまま、boot image / system partitionは変更しない）
- 再起動でroot・APatch・KernelPatchは消える

## 機能

- ワンショット実行:
  GhostLock KASLRリーク → root取得 → `kernelpatch.ko` ロード →
  `apd sepolicy --magisk --live` → `apd uid-listener` 起動
- APatch Manager (`me.bmax.apatch`) のインストール／起動（`assets/APatch.apk` は `fetch-apatch.ps1` / `fetch-apatch.sh` で取得）
- MD2 Dark UI（ステータスバッジ、実行ログ、クリア／エクスポートボタン）
- 上限付きの実行ログ永続化（`filesDir/last-run.log`）とアプリ専用外部領域へのワンタップ書き出し
- kbase失敗時の自動リトライ、再実行時の冪等性、画面OFF中のWakeLock保護
- 任意の起動時自動実行：`BOOT_COMPLETED` でforeground serviceを起動し、ワンショットを自動実行
- 連続再起動テスト用スクリプト（`xz3/stability-test.sh`）

## 構成

```text
app/
├── AndroidManifest.xml
├── build-all.ps1                     # 統合ビルド（Windows PowerShell + WSL）
├── build-all.sh                      # 統合ビルド（Linux/macOS/WSL）
├── build.ps1                         # Windows Android SDK/JDK でAPKをビルド
├── build-apk.sh                      # Linux/macOS Android SDK/JDK でAPKをビルド
├── build-native.sh                   # WSL/Linux で libghostlock.so をビルド
├── build-kernelpatch.sh              # WSL/Linux で kernelpatch.ko をビルド
├── fetch-apatch.ps1                  # APatch APK/apd/busybox を取得（Windows）
├── fetch-apatch.sh                   # APatch APK/apd/busybox を取得（Linux/macOS）
├── kernelpatch/                      # KernelPatch 4.9差分・compat・XZ3 config
│   ├── kp49-xz3.patch
│   ├── compat_4_9/
│   ├── akatsuki-4.9.config
│   └── README.md
├── res/                              # MD2 Dark リソース（layout/values/drawable/color）
├── src/com/ghostlock/xz3/
│   ├── MainActivity.java             # アプリ本体・処理フロー
│   ├── OneShotRunner.java            # Activity/Service共通ワンショットランナー
│   ├── AutoRunSettings.java          # 起動時自動実行設定
│   ├── BootCompletedReceiver.java    # BOOT_COMPLETED → foreground service
│   ├── AutoRunService.java           # foreground自動実行サービス＋通知
│   ├── RunLogStore.java              # 実行ログの永続化・書き出し
│   └── ui/                           # UiState / AppActions / MainScreen
├── assets/                           # ビルド/取得生成物・gitignore対象（未コミット）
│   ├── kernelpatch.ko                # XZ3 4.9.186向けKernelPatch LKM（build-kernelpatch.sh）
│   ├── apd                           # APatch daemon（fetch-apatchで抽出）
│   ├── busybox                       # APatch busybox（fetch-apatchで抽出）
│   └── APatch.apk                    # APatch Manager APK（fetch-apatchで取得）
├── native/armeabi-v7a/               # build-native.sh が生成・gitignore対象
│   └── libghostlock.so               # build/ghostlock64c（32-bit compat helper）
├── debug.keystore                    # ローカル生成・gitignore対象
└── .gitignore
```

## スクリーンショット

| ホーム画面 | ワンショット完了 |
|---|---|
| <img src="../docs/screenshots/xz3-app-main.png" width="280" alt="XZ3 GhostLock ホーム画面"> | <img src="../docs/screenshots/xz3-app-done.png" width="280" alt="XZ3 GhostLock ワンショット完了ログ"> |

## 必要な環境

### 端末
- Sony Xperia XZ3 SoftBank 801SO（`akatsuki-sbm`）
- build `52.1.D.0.382` / kernel `4.9.186-perf+`
- USBデバッグ有効、PCから `adb` 接続できること

### ビルド環境
- Windows側:
  - Android SDK（`ANDROID_SDK_ROOT` / `ANDROID_HOME`、または `%LOCALAPPDATA%\Android\Sdk`）
  - JDK（`JAVA_HOME`、または Android Studio同梱JBR）
  - `build-tools`（既定 `37.0.0`）と `platforms/android-36`
- WSL/Linux側（ネイティブヘルパー・KernelPatchビルド用）:
  - Android NDK（`NDK` / `ANDROID_NDK_HOME` / `ANDROID_NDK_ROOT`、または候補パス自動探索）
  - `aarch64-linux-gnu-gcc`、`make`、`flex`、`bison`、`bc`、`libelf-dev`
  - KernelPatchソース（上流 `0.13.9` / `d4c88d6`）
  - XZ3 4.9.186カーネルツリー（`sjllls/android_kernel_sony_sdm845` の `stock-import`）
  - `git`

## ビルド

### 統合ビルド（おすすめ）

Windows PowerShell + WSL:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File app/build-all.ps1
```

Linux / macOS / WSL（Linux版Android SDKを使用）:

```bash
./app/build-all.sh
```

依存関係の詳細・OS別パッケージ例は [`../BUILDING.ja.md`](../BUILDING.ja.md) を参照してください。

処理順序:

1. `fetch-apatch.ps1` — APatch APK / `apd` / `busybox` を用意（既存assetsがあればスキップ）
2. `build-native.sh` — `build/ghostlock64c` をビルドし `app/native/armeabi-v7a/libghostlock.so` へコピー
3. `build-kernelpatch.sh` — KernelPatch差分適用・compat配置・`kernelpatch.ko` ビルド
4. `build.ps1` — リソースコンパイル・Javaコンパイル・APK署名・検証

主なオプション:

| オプション | 説明 |
|---|---|
| `-SkipApatch` | APatch取得を省略 |
| `-SkipNative` | `libghostlock.so` ビルドを省略 |
| `-SkipKernelPatch` | `kernelpatch.ko` ビルドを省略 |
| `-ForceApatch` | 既存APatch assetsを無視して再取得 |
| `-ApatchTag 11282` | 取得するAPatchリリースタグ |
| `-Ndk <path>` | WSL側NDKパスを明示 |
| `-KernelDir <path>` | WSL側カーネルツリーパスを明示 |
| `-KpDir <path>` | WSL側KernelPatchパスを明示 |

Windowsパスを `-Ndk` / `-KernelDir` / `-KpDir` に渡した場合は、`wsl.exe wslpath` でWSLパスへ変換します。

### 個別ビルド

```bash
# 1. APatch APK / apd / busybox
powershell.exe -File app/fetch-apatch.ps1   # Windows
./app/fetch-apatch.sh                        # Linux/macOS

# 2. libghostlock.so（WSL/Linux）
./app/build-native.sh

# 3. kernelpatch.ko（WSL/Linux）
./app/build-kernelpatch.sh

# 4. APKのみ
powershell.exe -File app/build.ps1           # Windows
./app/build-apk.sh                           # Linux/macOS
```

### 各スクリプトの詳細

#### `fetch-apatch.ps1`
- GitHub Releases（`bmax121/APatch`）からAPatch Manager APKを取得
- APK内の `lib/arm64-v8a/libapd.so` を `assets/apd`、`libbusybox.so` を `assets/busybox` として抽出
- `-Tag` でリリース指定、`-UseLatest` で最新、`-Force` で再取得、`-ExpectedSha256` で検証可能
- `kernelpatch.ko` はAPatch Managerのリリースには含まれないため、別途 `build-kernelpatch.sh` で生成

#### `build-native.sh`
- `make ... compat` を実行して `build/ghostlock64c` を生成
- NDKは環境変数 → SDK配下 `ndk/*` → `$HOME/.cache/android-ndk/*` → `/opt/android-ndk*` の順で自動探索
- 出力を `app/native/armeabi-v7a/libghostlock.so` にコピー
- 上書き: `NDK=...`、`OUT_DIR=...`

#### `build-kernelpatch.sh`
- `app/kernelpatch/kp49-xz3.patch` を KernelPatch `d4c88d6` に適用（既に適用済みならスキップ）
- `app/kernelpatch/compat_4_9/` を `$KP_DIR/lkm/compat_4_9/` へ配置
- カーネルツリーに `.config` が無ければ `akatsuki-4.9.config` を配置して `olddefconfig` / `modules_prepare`
- 以下でビルド:
  ```bash
  make -C "$KERNEL_DIR" ARCH=arm64 CROSS_COMPILE=aarch64-linux-gnu- \
    M="$KP_DIR/lkm" src="$KP_DIR/lkm" \
    CONFIG_KP_LKM=m CONFIG_KP_49_COMPAT=y modules
  ```
- 出力 `$KP_DIR/lkm/kernelpatch.ko` を `app/assets/kernelpatch.ko` へコピー
- 上書き: `KP_DIR=...`、`KERNEL_DIR=...`、`CROSS_COMPILE=...`、`OUT=...`
- KernelPatch / カーネルツリーは一般的な候補パスを自動探索（`KP_DIR` / `KERNEL_DIR` 指定時はそちらを優先）

#### `build.ps1`
- `aapt2 compile` → `aapt2 link --java`（`R.java`生成）→ `javac` → `jar`/`d8` →
  APKへ `classes.dex` と `libghostlock.so` 追加 → `zipalign` → `apksigner` → `verify`
- `ANDROID_BUILD_TOOLS`（既定 `37.0.0`）、`ANDROID_PLATFORM`（既定 `android-36`）でバージョン上書き
- `debug.keystore` が無ければ自動生成（署名はdebug署名）
- 出力: `app/build/XZ3GhostLock-debug.apk`

## インストールと実行

```bash
adb push app/build/XZ3GhostLock-debug.apk /data/local/tmp/XZ3GhostLock.apk
adb shell pm install -r /data/local/tmp/XZ3GhostLock.apk
adb shell am start -n com.ghostlock.xz3/.MainActivity
```

`adb install` がホスト環境で失敗する場合は、上記の `adb push` + `pm install -r` を使用してください。

アプリ画面の操作:
- **Run One-Shot**: 一時root取得〜APatchセットアップを実行
- **Install APatch**: `assets/APatch.apk` をインストール（未許可の場合は「不明なアプリのインストール」設定へ誘導）
- **Open APatch**: APatch Managerを起動
- **Auto-run on boot: Off/On**: 起動時自動実行のトグル（既定Off）
- **Export**: 実行ログをアプリ専用外部領域へコピー
  （`Android/data/com.ghostlock.xz3/files/ghostlock-last-run.log`）
- **Clear Log**: 画面ログをクリア（永続ログは次回実行／Exportまで保持）

実行ログ:
- アプリ／ヘルパーの各ログ行を `filesDir/last-run.log` に `HH:mm:ss.SSS` の時刻付きで追記（上限付きで末尾を保持）。
- ヘルパーのステージ行は経過時間付き（`stage root.krw (+45.123s)`）、stamp cycleはhit/missの所要時間とprobe数を記録し、
  アプリはワンショット全体の経過時間も出力（`one-shot result exit=0 elapsed=...ms`）。
- **Export** でタイムスタンプ付きのコピーを
  `/sdcard/Android/data/com.ghostlock.xz3/files/ghostlock-last-run.log` に書き出します。
  `adb pull /sdcard/Android/data/com.ghostlock.xz3/files/ghostlock-last-run.log` で取得できます。

起動時自動実行:
- アプリで **Auto-run on boot: On** を一度設定すると、次回起動時に `BootCompletedReceiver` が
  `AutoRunService` をforeground serviceとして起動し、同じワンショットヘルパーを実行して通知を表示します。
- `BOOT_COMPLETED` は初回ユーザーアンロック後に配送されます（アンロック前はCEの `filesDir` と `/data/adb` が使えないため）。
  force-stopされたアプリは再起動時に `BOOT_COMPLETED` を受け取らず、次回手動起動まで自動実行されません。
- 自動実行は `exit=8`（PGD後失敗）でリトライせず、ハングしたヘルパーもkillしません。復旧メッセージをログに出してサービスを停止します。
  APatchの `post-fs-data` モジュールフックは実行しません。

コマンドラインから自動実行する場合:

```bash
adb shell am start -n com.ghostlock.xz3/.MainActivity --ez autorun true
```

- `autorun=true` の外部Intentでは、誤実行防止のため **確認ダイアログ** が表示されます。
  「Start」を押すと実行します。
- 既にActivityが起動している場合は `onNewIntent()` 経由で同じ確認ダイアログを表示します。
- 実行中は二重起動を防止し、`PARTIAL_WAKE_LOCK` と画面常時ONを保持します。

## 権限について

`AndroidManifest.xml` で以下を使用します。

| 権限 | 用途 |
|---|---|
| `android.permission.INTERNET` | Javaでは未使用だが、ネイティブヘルパーが `AF_INET` / `AF_INET6` ソケット（stamp用TCPソケット、bind listener）を作成するため必要 |
| `android.permission.REQUEST_INSTALL_PACKAGES` | 同梱APatch Manager APKのインストール |
| `android.permission.WAKE_LOCK` | 実行中の `PARTIAL_WAKE_LOCK` |
| `android.permission.RECEIVE_BOOT_COMPLETED` | 任意の起動時自動実行トリガー |
| `android.permission.FOREGROUND_SERVICE` | 起動時自動実行用foreground service |

## 実行フロー（概要）

アプリプロセスは通常のadb shellと異なり、Seccomp=2 / untrusted_app で動作します。

1. ヘルパー（`libghostlock.so` = `ghostlock64c`）をアプリプロセスから起動
2. `prepare_reclaimed_page()` でmm_structキャッシュを shaping し、制御ページを確保
3. `/dev/ashmem` がSELinuxで拒否される場合、独立した偽lock/waiter 4組で
   `selinux_enforcing` の4バイトをUAF書き込みで0にする
4. `ashmem_misc.fops` を偽fopsへ差し替え、カーネルR/Wを確立
5. KASLRリーク（隔離子プロセス＋pgd hijack）→ `--slide` 付きでヘルパーを `execv`
6. root取得（uid=0、全capability。セットアップ中はSELinuxを一時的にPermissiveにする）
7. 現在タスクの `seccomp`（`task_struct + 0x8d8`）と `TIF_SECCOMP` をクリア
8. `kernelpatch.ko` を `finit_module`
9. `/data/adb/apd` 配置、`/data/adb/ap/bin/busybox` 配置とapplet symlink作成
10. `apd sepolicy --magisk --live` を実行
11. `apd uid-listener` を `u:r:magisk:s0` contextで起動し、exec完了まで待機
12. kbase child / live child B / apd をroot化（`init_cred` のusageを固定し、子のcredを `init_cred` へ差し替え。失敗時は従来のin-place patch）・root cgroupへ移動・`oom_score_adj=-1000`
13. `ashmem_misc.fops` を実FSの `ashmem_fops` に復元
14. 終了前に `selinux_enforcing=1`（Enforcing）へ戻す（GhostLock rootデーモンは残さない）
15. APatch失敗時もfopsとEnforcingを復元して `exit=7`。fops復元に失敗した場合のみPermissiveのデーモン保持へフォールバック

## 安定性・信頼性対策

- mm_structリークのプローブ数32768、遅延ヒット不足時は広域ブルートフォースでハングせず高速失敗
- ヘルパー側kbaseステージ最大3回、アプリ側kbase失敗時最大2回の自動リトライ
- PGD上書き前の失敗時のみ停止中live childを安全に回収
- KASLR子プロセス/B/apdの `oom_score_adj=-1000`（LMK/OOM対策）
- kbase child/Bのroot credential化と全スレッドのアプリcgroupからの分離
  （`force-stop` やアプリ更新後も偽PGD保持プロセスが生存）
- `root_listener` / shell listenerの `SOCK_CLOEXEC` とapd起動前fdクローズ
  （再実行時の `EADDRINUSE` 対策）
- 再実行時は `kernelpatch` ロード済み・既存 `apd uid-listener` を検出して再利用
- KernelPatch `kp_commit_su()` で `TIF_SECCOMP` と `seccomp.mode` を解除
  （APatch Managerのlibsu RootServerMainがSIGSYSする問題を解消）
- `assets/busybox` を自動配置（APatchモジュールインストール対応）
- APatchセットアップ後は `apd uid-listener` を `u:r:magisk:s0` で起動し、SELinuxをEnforcingへ戻す
  （Enforcing下で `kp -c id`、APatch Manager、モジュール一覧、2回目ワンショットを確認済み）
- `init_cred`（プロファイル `address.init_cred`）のusageを `0x40000000` に固定してから、kbase子プロセス/Bの
  `real_cred`/`cred` を差し替える（失敗時は従来のin-place credential patchへフォールバック）
- ステージログ（`kbase.*` / `root.*`）で失敗箇所を特定可能。PGD上書き後の失敗は子プロセスBをkillせず `exit=8` を返し、
  通常再起動が必要（force-stop禁止）。reclaim保持の致命的失敗も `normal reboot required` を明示。
  アプリはヘルパー出力が180秒止まった場合に警告を表示する。
- one-shotのkbase子プロセスと固定子プロセスBは `setsid()` でアプリのセッション/プロセスグループから分離する。
  APatchソフトリブート（`stop`/`start`）で偽PGDの子プロセスが終了しmmスラブを破壊するのを防ぐ

## 連続安定性テスト

```bash
# 5回: 再起動→アプリワンショット→root/モジュール確認→300秒滞在監視
ITERATIONS=5 DWELL=300 ./xz3/stability-test.sh
```

adbが手元にある場合はそのまま実行できます。別ホストの端末を操作する場合:

```bash
HOST=user@host SSH_BIN=ssh SERIAL=<serial> ITERATIONS=5 DWELL=300 ./xz3/stability-test.sh
```

主な環境変数: `ITERATIONS`（既定5）、`DWELL`（既定300秒）、`APK`、`OUT`、`INSTALL_APK`、`WAIT_SECONDS`。
結果は `xz3/stability-results-YYYYMMDD-HHMMSS.log`（gitignore対象）に保存されます。
テスト中は端末のUSBデバッグ許可が必要です。

検証済み結果（2026-12-21）:
- 5回連続再起動テスト: 5/5合格（全回 `exit=0`、`kp_root=yes`、`kernelpatch=yes`、`apd_oom=-1000`、滞在中の再起動なし）
- APatch Manager: `KernelPatch 0.13.9` 認識、rootプロセス正常終了
- APatchモジュール: `GhostLock Test` のインストールとAPModule UI表示
- 詳細: [`../xz3/FINDINGS.ja.md`](../xz3/FINDINGS.ja.md)

## トラブルシュート

### `build.ps1` で `aapt2.exe` が見つからない
`ANDROID_SDK_ROOT` / `ANDROID_HOME` が `build-tools\<version>` を含むSDKを指しているか確認してください。
`ANDROID_BUILD_TOOLS`（既定 `37.0.0`）と `ANDROID_PLATFORM`（既定 `android-36`）で変更できます。
`%LOCALAPPDATA%\Android\Sdk` に該当バージョンがあればフォールバックします。

### `build-native.sh` でNDKが見つからない
`NDK=/path/to/android-ndk` または `ANDROID_NDK_HOME` / `ANDROID_NDK_ROOT` を設定してください。

### `build-kernelpatch.sh` でKernelPatch / カーネルツリーが見つからない
`KP_DIR` / `KERNEL_DIR` を設定するか、以下を配置してください:
```bash
git clone https://github.com/bmax121/KernelPatch.git ~/KernelPatch
git -C ~/KernelPatch checkout d4c88d6
git clone -b stock-import https://github.com/sjllls/android_kernel_sony_sdm845.git ~/sjllls-stock-import
```
パッチ競合が出る場合は、KernelPatchが上流 `d4c88d6` または本リポジトリのパッチ適用済み状態かを確認してください。

### `adb install` が失敗する
`adb push` + `adb shell pm install -r` を使用してください。
更新時に署名不一致が出る場合は、同じ `app/debug.keystore` を使うか、一度アンインストールしてください。

### 再実行時に `kernelpatch already loaded` / `uid-listener already running` と出る
正常動作です。既存モジュール・listenerを再利用します。

### 実行中に再起動した / 途中で失敗した
一時rootは再起動で消えます。端末の再起動後にアプリの **Run One-Shot** を再実行してください。
kbase失敗時は自動リトライされます。

## セキュリティ・注意事項

- 本リポジトリは所有端末または許可を得た端末での検証・研究用です。第三者端末には使用しないでください。
- 一時rootのみで、bootloader unlockやboot image / system partitionの改変は行いません。
- 再起動でroot・APatch・KernelPatchは消えます。
- 出力APKはdebug署名です。`app/debug.keystore` はgitignore対象であり、公開リポジトリに含めないでください。
- `app/assets/` はローカル生成物でgitignore対象です。第三者バイナリの来歴は [`../THIRD_PARTY_NOTICES.ja.md`](../THIRD_PARTY_NOTICES.ja.md) を参照してください。
- テストログや `xz3/artifacts/` などのローカル生成物はgitignore対象です。端末固有情報を含む場合があるため公開しないでください。

## 関連ドキュメント

- [`../README.ja.md`](../README.ja.md) — リポジトリ全体
- [`../BUILDING.ja.md`](../BUILDING.ja.md) — ビルド依存関係・OS別パッケージ・ビルドコマンド
- [`../xz3/README.ja.md`](../xz3/README.ja.md) — XZ3移植概要・CLI手順
- [`../xz3/FINDINGS.ja.md`](../xz3/FINDINGS.ja.md) — 技術的知見・解析・検証結果
- [`../THIRD_PARTY_NOTICES.ja.md`](../THIRD_PARTY_NOTICES.ja.md) — 第三者バイナリの来歴
- [`kernelpatch/README.ja.md`](kernelpatch/README.ja.md) — KernelPatchビルド入力
