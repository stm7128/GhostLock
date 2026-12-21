# GhostLock XZ3 のビルド（アプリ + ヘルパー + KernelPatch）

[English](BUILDING.md) | [日本語](BUILDING.ja.md)

XZ3移植向けのビルド依存関係、環境変数、ビルドコマンドをまとめます。
使い方・実行時の詳細は [`app/README.ja.md`](app/README.ja.md)、
[`xz3/README.ja.md`](xz3/README.ja.md)、[`app/kernelpatch/README.ja.md`](app/kernelpatch/README.ja.md) を参照してください。

## ビルド経路

| 環境 | 統合ビルド | APKのみ | APatch取得 | ネイティブヘルパー | KernelPatch |
|---|---|---|---|---|---|
| Windows PowerShell + WSL | `app/build-all.ps1` | `app/build.ps1` | `app/fetch-apatch.ps1` | `app/build-native.sh` (WSL) | `app/build-kernelpatch.sh` (WSL) |
| Linux / macOS / WSL (Linux SDK) | `app/build-all.sh` | `app/build-apk.sh` | `app/fetch-apatch.sh` | `app/build-native.sh` | `app/build-kernelpatch.sh` |

注意:
- `build-apk.sh` は **Linux/macOS版Android SDKバイナリ**（`aapt2`, `d8`, `zipalign`, `apksigner`）が必要です。
  WindowsのAndroid SDKを使う場合は `build.ps1`（または `build-all.ps1`）を使用してください。
- `build-all.ps1` は `wsl.exe` 経由で `build-native.sh` / `build-kernelpatch.sh` を実行します。
- `build-all.sh` はシェル内で完結し、WSL/Linux/macOSで使用できます。

## 依存関係一覧

| コンポーネント | 必要なツール / パッケージ | 備考 |
|---|---|---|
| APKビルド（Windows） | PowerShell 5+、JDK 17+（`javac`, `jar`, `keytool`）、Android SDK `build-tools` + `platforms/android-36` | `.NET` の `System.IO.Compression` で `classes.dex` とネイティブライブラリを追加 |
| APKビルド（Linux/macOS） | Bash 4+、JDK 17+（`javac`, `jar`, `keytool`）、Android SDK `build-tools` + `platforms/android-36`、`python3` | Python `zipfile` で `classes.dex` とネイティブライブラリを追加 |
| APatch取得（Windows） | PowerShell 5+（`Invoke-RestMethod` / `Invoke-WebRequest`） | GitHub API / Releasesへのネットワークアクセス |
| APatch取得（Linux/macOS） | Bash、`curl` または `wget`、`python3` | GitHub API / Releasesへのネットワークアクセス |
| ネイティブヘルパー | Android NDK（r27d推奨）、GNU `make`、Bash | MakefileはNDKの `clang` を使用。システムのクロスコンパイラは不要 |
| KernelPatch LKM | KernelPatchソース、XZ3 4.9.186カーネルツリー、`aarch64-linux-gnu-gcc`、`make`、`flex`、`bison`、`bc`、`libelf-dev`、`git`、Bash | `akatsuki-4.9.config` は `app/kernelpatch/` に同梱 |
| 端末配置・テスト | `adb`（Android platform-tools）、USBデバッグ有効 | 別ホスト経由の場合は `ssh` も任意で使用 |

推奨バージョン:
- Android SDK: `build-tools;37.0.0`, `platforms;android-36`
- JDK: 17以上（Android Studio JBR可）
- Android NDK: r27d（`android-ndk-r27d`）
- KernelPatch: 0.13.9（`d4c88d6`）
- XZ3カーネルツリー: `sjllls/android_kernel_sony_sdm845` の `stock-import`（4.9.186）
- APatchリリースタグ: `11282`（または `--use-latest` / `-UseLatest`）

## OSパッケージの例

### Debian / Ubuntu（WSLまたはLinux）

```bash
sudo apt-get update
sudo apt-get install -y \
  build-essential make git curl wget python3 unzip \
  openjdk-17-jdk \
  gcc-aarch64-linux-gnu flex bison bc libelf-dev libssl-dev
```

- `openjdk-17-jdk` は一例です。Android Studio JBRなどJDK 17+でも構いません。
- `libssl-dev` はモジュールビルドで常に必須ではありませんが、カーネルツリーによってはOpenSSLヘッダ不足を防げます。
- Android SDK/NDKは別途用意してください（下記参照）。

### Fedora / RHEL系（例）

```bash
sudo dnf install -y make git curl wget python3 unzip java-17-openjdk-devel \
  gcc-aarch64-linux-gnu flex bison bc elfutils-libelf-devel openssl-devel
```

### macOS（ヘルパー/APKのみ）

```bash
brew install python3 openjdk make
```

KernelPatchのクロスビルドはLinux/WSL推奨です。macOSで行う場合は
`aarch64-linux-gnu-` クロスツールチェインとLinuxカーネルツリーが必要です。

## Android SDK / NDKの準備

`ANDROID_SDK_ROOT`（または `ANDROID_HOME`）を、以下を含むSDKに設定します:

- `build-tools/37.0.0`（`aapt2`, `d8`, `zipalign`, `apksigner`）
- `platforms/android-36/android.jar`
- `platform-tools/adb`（端末配置・テスト用）
- NDK: `$ANDROID_SDK_ROOT/ndk/<version>` または独立したNDKディレクトリ

`sdkmanager` の例:

```bash
sdkmanager "platform-tools" "platforms;android-36" "build-tools;37.0.0"
# SDK管理のNDKを使う場合（任意）:
sdkmanager "ndk;27.0.12077973"
```

`build.ps1` / `build-apk.sh` は `build-tools/37.0.0` と `platforms/android-36` を優先し、
`ANDROID_BUILD_TOOLS` / `ANDROID_PLATFORM` 未指定時は見つからなければ最新のインストール済みバージョンへフォールバックします。

## KernelPatchとカーネルツリーの準備

```bash
git clone https://github.com/bmax121/KernelPatch.git ~/KernelPatch
git -C ~/KernelPatch checkout d4c88d6

git clone -b stock-import https://github.com/sjllls/android_kernel_sony_sdm845.git ~/sjllls-stock-import
```

`app/build-kernelpatch.sh` は必要に応じて `app/kernelpatch/kp49-xz3.patch` を適用し、
`app/kernelpatch/compat_4_9/` をコピー、カーネルツリーに `.config` が無ければ
`akatsuki-4.9.config` を配置して `CONFIG_KP_LKM=m CONFIG_KP_49_COMPAT=y` でビルドします。

KernelPatchソースとカーネルツリーは一般的な候補パスから自動探索されます。
別の場所にある場合は `KERNEL_DIR` / `KP_DIR` を設定してください。

## 環境変数

| 変数 | 使用スクリプト | 説明 |
|---|---|---|
| `ANDROID_SDK_ROOT` / `ANDROID_HOME` | APKビルド | Android SDKパス |
| `ANDROID_BUILD_TOOLS` | APKビルド | build-toolsバージョン（既定 `37.0.0`） |
| `ANDROID_PLATFORM` | APKビルド | platformディレクトリ名（既定 `android-36`） |
| `JAVA_HOME` | APKビルド、`d8`/`apksigner` | JDK 17+パス |
| `NDK` / `ANDROID_NDK_HOME` / `ANDROID_NDK_ROOT` | `build-native.sh` | Android NDKパス |
| `KP_DIR` | `build-kernelpatch.sh` | KernelPatchソースパス |
| `KERNEL_DIR` | `build-kernelpatch.sh` | XZ3カーネルツリーパス |
| `CROSS_COMPILE` | `build-kernelpatch.sh` | クロスプレフィックス（既定 `aarch64-linux-gnu-`） |
| `OUT` / `OUT_DIR` | ヘルパー/KernelPatch | 出力ファイル/ディレクトリ上書き |
| `APATCH_TAG` / `--tag` / `-ApatchTag` | APatch取得 | APatchリリースタグ（既定 `11282`） |
| `USE_LATEST` / `--use-latest` / `-UseLatest` | APatch取得 | 最新リリースを使用 |
| `FORCE` / `--force` / `-ForceApatch` | APatch取得 | assetsを再取得 |
| `EXPECTED_SHA256` / `--expected-sha256` | APatch取得 | ダウンロードAPKのハッシュ検証 |
| `APK`, `ITERATIONS`, `DWELL`, `HOST`, `SSH_BIN`, `SERIAL` | `xz3/stability-test.sh` | テスト設定・リモートホスト |

## ビルドコマンド

### Windows PowerShell + WSL

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File app/build-all.ps1
```

オプション: `-SkipApatch`, `-SkipNative`, `-SkipKernelPatch`, `-ForceApatch`, `-ApatchTag 11282`,
`-Ndk <path>`, `-KernelDir <path>`, `-KpDir <path>`。

### Linux / macOS / WSL（Linux SDK）

```bash
./app/build-all.sh
```

オプション: `--skip-apatch`, `--skip-native`, `--skip-kernelpatch`, `--force-apatch`,
`--apatch-tag 11282`, `--ndk <path>`, `--kernel-dir <path>`, `--kp-dir <path>`。

### 個別実行

```bash
# APatch APK / apd / busybox
powershell.exe -File app/fetch-apatch.ps1        # Windows
./app/fetch-apatch.sh                             # Linux/macOS

# ネイティブヘルパー -> app/native/armeabi-v7a/libghostlock.so
./app/build-native.sh

# KernelPatch -> app/assets/kernelpatch.ko
./app/build-kernelpatch.sh

# APK -> app/build/XZ3GhostLock-debug.apk
powershell.exe -File app/build.ps1                # Windows
./app/build-apk.sh                                # Linux/macOS
```

## ビルド成果物

| 成果物 | パス |
|---|---|
| Android APK（debug署名） | `app/build/XZ3GhostLock-debug.apk` |
| ネイティブヘルパー | `app/native/armeabi-v7a/libghostlock.so` |
| KernelPatch LKM | `app/assets/kernelpatch.ko` |
| APatch Manager / apd / busybox | `app/assets/APatch.apk`, `app/assets/apd`, `app/assets/busybox` |
| ローカル署名鍵（gitignore対象） | `app/debug.keystore` |

`app/assets/` と `app/native/` はgitignore対象です。fresh cloneにはAPatch/KernelPatchのバイナリと
`libghostlock.so` が含まれないため、`build.ps1` / `build-apk.sh` の前に
`fetch-apatch.*`、`build-native.sh`、`build-kernelpatch.sh`（または `build-all.*`）を実行してください。

## 検証チェックリスト

```bash
# APK署名検証
"$ANDROID_SDK_ROOT/build-tools/37.0.0/apksigner" verify --verbose app/build/XZ3GhostLock-debug.apk
# Windowsの場合:
app\build\...\apksigner.bat verify --verbose app\build\XZ3GhostLock-debug.apk

# ファイルハッシュ
sha256sum app/native/armeabi-v7a/libghostlock.so app/assets/kernelpatch.ko
```

端末での確認:
```bash
adb shell /system/bin/kp -c "id; cat /proc/self/attr/current"
# uid=0(root) ... context=u:r:magisk:s0

ITERATIONS=5 DWELL=300 ./xz3/stability-test.sh
```

## トラブルシュート

- **Android SDK / build-tools / platformが見つからない**: `ANDROID_SDK_ROOT`（または `ANDROID_HOME`）を設定し、
  必要なら `ANDROID_BUILD_TOOLS` / `ANDROID_PLATFORM` を指定してください。
- **Linuxスクリプトが `.exe` やWindowsパスで失敗する**: `build-apk.sh` はLinux/macOS版Android SDKを前提とします。
  WSLでWindows SDKを使う場合は `powershell.exe -File app/build.ps1` または `app/build-all.ps1` を使用してください。
- **NDKが見つからない**: `NDK` / `ANDROID_NDK_HOME` / `ANDROID_NDK_ROOT` を設定してください。
- **KernelPatch / カーネルツリーが見つからない**: `KP_DIR` / `KERNEL_DIR` を設定してください。
- **KernelPatchのパッチ競合**: KernelPatch `d4c88d6` または適用済みツリーを使用してください。
- **APatchのダウンロードに失敗する**: `api.github.com` / `github.com` へのネットワークアクセスを確認してください。
  `fetch-apatch.sh` は `curl` または `wget` と `python3` が必要です。
- **更新時に署名不一致**: 同じ `app/debug.keystore` を使うか、一度アンインストールしてください。
