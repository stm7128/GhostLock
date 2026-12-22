# GhostLock 4.9 — Xperia XZ3 (801SO) フォーク

[English](README.md) | [日本語](README.ja.md)

このリポジトリは、GhostLock 4.9 を **Sony Xperia XZ3 SoftBank 801SO
（`akatsuki-sbm`）**、kernel `4.9.186-perf+` / build `52.1.D.0.382`（aarch64）
向けにフォークしたものです。CVE-2026-43499 による一時rootワンショット、
KernelPatch/APatch統合、Androidアプリラッパー（`com.ghostlock.xz3`）、
安定性強化を追加しています。状態とクイックスタートは下のXZ3セクション、
ビルド要件は [`BUILDING.ja.md`](BUILDING.ja.md) を参照してください。

上流GhostLock 4.9のエンジンは引き続きプロファイル駆動で、4.9（Fire OS 7、
arm/arm64）を `configfs-mm-reclaim-v1` / `ion-phys-v1`、5.15（Fire OS 8、arm）を
`tty-ldisc-callgadget-v1` で扱います。`root.sh` が適切なバイナリとプロファイルを
自動選択するため、1つのZIPで複数端末に対応します。上流のFire TV向けプロファイル・
スクリプトも残していますが、このフォークの主対象はXZ3移植です。

上流プロジェクトのXDAスレッド:
https://xdaforums.com/t/temp-root-fire-os-7-4-9-amazon-fire-televisions.4812406/

## Credits

- [CyberMeowfia](https://github.com/NebuSec/CyberMeowfia): original IonStack (CVE-2026-43499) exploit
- [Pro-me3us](https://github.com/Pro-me3us): Fire TV firmware URL collection
- [dorl0w](https://xdaforums.com/m/dorl0w.13461530/): original hazel port
- [SweenWolf](https://github.com/sweenwolf): Launcher Manager
- (XDA) Kenneth majors, bibikalka: testing

## Sony Xperia XZ3 (801SO / akatsuki-sbm) port

このツリーには Sony Xperia XZ3 SoftBank 801SO
（kernel `4.9.186-perf+`、build `52.1.D.0.382`、aarch64）向けの移植も含まれています。

- CVE-2026-43499 による一時rootワンショット
- KernelPatch 4.9 LKM + APatch Manager / `apd` 統合
- Androidアプリラッパー（`com.ghostlock.xz3`、MD2 Dark UI）
- 自動リトライ、再実行の冪等性、OOM/cgroup保護、5回連続再起動テスト
- APatchセットアップ後は `apd uid-listener` を `u:r:magisk:s0` で起動し、SELinuxをEnforcingへ復帰

**状態:** 801SO実機で一時root、APatch/KernelPatchロード、
`/system/bin/kp -c id`（`uid=0(root) context=u:r:magisk:s0`）、
5回連続再起動テスト（各300秒滞在監視、5/5合格）を確認済みです。

**重要:** 一時rootのみです。bootloaderはロックされたままで、boot imageや
system partitionは変更しません。root・APatch・KernelPatchは再起動で消え、
KASLRスライドも起動ごとに変化します。

### クイックスタート（アプリ）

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

アプリで **Run One-Shot** を押します。ビルド要件・オプション・権限・UI・
トラブルシュートは [`app/README.ja.md`](app/README.ja.md) を参照してください。

### PCのみで実行（APKインストールなし）

APKをインストールせず、PCから `adb` だけでエクスプロイトを実行できます。

```bash
# PC側でヘルパー/assetsをビルド（どちらか）
./app/build-all.sh
# または: powershell.exe -NoProfile -ExecutionPolicy Bypass -File app/build-all.ps1

# ヘルパーを配置してroot取得（rootのみ）
adb push build/ghostlock64c /data/local/tmp/ghostlock64c
adb shell chmod 755 /data/local/tmp/ghostlock64c
adb shell "timeout -s KILL 130 /data/local/tmp/ghostlock64c --kbase --no-shell"
adb shell /sbin/su -c id
```

KernelPatch/APatch統合もアプリなしで実行する場合:

```bash
adb push app/assets/kernelpatch.ko /data/local/tmp/kernelpatch.ko
adb push app/assets/apd /data/local/tmp/apd
adb push app/assets/busybox /data/local/tmp/busybox
adb shell "timeout -s KILL 155 /data/local/tmp/ghostlock64c --kbase --apatch --no-shell"
adb shell /system/bin/kp -c "id; cat /proc/self/attr/current"
```

- APKはインストールせず、`adb` と `/data/local/tmp` へpushしたファイルのみを使用します。
- ホスト側の接続が切れても端末側にプロセスが残らないよう、端末側の `timeout -s KILL` を使用してください。
- root/APatchは一時的で、再起動で消えます。
- CLIオプション・注意点は [`xz3/README.ja.md`](xz3/README.ja.md) を参照してください。

### スクリーンショット

| ホーム画面 | ワンショット完了 |
|---|---|
| <img src="docs/screenshots/xz3-app-main.png" width="280" alt="XZ3 GhostLock ホーム画面"> | <img src="docs/screenshots/xz3-app-done.png" width="280" alt="XZ3 GhostLock ワンショット完了ログ"> |

### ドキュメント

- [`BUILDING.ja.md`](BUILDING.ja.md) — ビルド依存関係、OS別パッケージ、環境変数、ビルドコマンド
- [`xz3/README.ja.md`](xz3/README.ja.md) — XZ3移植概要、CLI/アプリ手順、ビルド、制限
- [`xz3/FINDINGS.ja.md`](xz3/FINDINGS.ja.md) — カーネル解析、エクスプロイト設計、検証結果
- [`app/README.ja.md`](app/README.ja.md) — Androidアプリのビルド・実行・UI・権限・トラブルシュート
- [`app/kernelpatch/README.ja.md`](app/kernelpatch/README.ja.md) — KernelPatch 4.9ビルド入力とパッチ内容
- [`xz3/tools/README.ja.md`](xz3/tools/README.ja.md) — 解析ツール
- [`THIRD_PARTY_NOTICES.ja.md`](THIRD_PARTY_NOTICES.ja.md) — 第三者バイナリと来歴（`app/assets/` は生成物・gitignore対象）
- [`CONTRIBUTING.ja.md`](CONTRIBUTING.ja.md) / [`SECURITY.ja.md`](SECURITY.ja.md) — コントリビューション・セキュリティ方針
- [`xz3-opt`](https://github.com/stm7128/xz3-opt) — オプションの APatch モジュール（オフライン WebUI 付き：zram・充電制限・FHD+ 切替・CPU 上限クロック・可逆 debloat）

### リポジトリ構成（XZ3関連）

```text
src/                  GhostLock 4.9エンジン（+ src/devices/akatsuki.h）
profiles/             デバイスプロファイル定義（akatsuki-sbm-52.1.D.0.382.conf）
app/                  Androidアプリ、UIリソース、ビルドスクリプト、生成assets
app/kernelpatch/      KernelPatch 4.9パッチ、compatヘッダ、XZ3カーネルconfig
xz3/                  移植メモ、FINDINGS、解析ツール、安定性テスト
THIRD_PARTY_NOTICES.md
```

`xz3/artifacts/`（大きいカーネル/ブート解析ファイル）、`build/`、`app/build/`、
署名鍵、実行ログはgitignore対象です。
