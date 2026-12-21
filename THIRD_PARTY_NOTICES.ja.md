# 第三者ソフトウェアに関する通知

`app/assets/` には、XZ3 GhostLockアプリが使用する第三者のprebuiltバイナリが配置されます。
このディレクトリはgitignore対象であり、`app/fetch-apatch.*` と `app/build-kernelpatch.sh` によって
ローカルで生成・取得されます（バイナリ自体はリポジトリにコミットされません）。

[English](THIRD_PARTY_NOTICES.md) | [日本語](THIRD_PARTY_NOTICES.ja.md)

- `app/assets/APatch.apk`, `app/assets/apd`, `app/assets/busybox`
  - APatch Manager APK（`me.bmax.apatch`、version 11282）から抽出。
  - `apd` は `lib/arm64-v8a/libapd.so`、`busybox` は `lib/arm64-v8a/libbusybox.so`。
  - 上流: [bmax121/APatch](https://github.com/bmax121/APatch) と
    [bmax121/KernelPatch](https://github.com/bmax121/KernelPatch)
    （ソースとライセンス条件は各リポジトリを参照）。
  - `app/fetch-apatch.ps1` でAPatch Managerを再取得し、`apd` / `busybox` を抽出できます。
- `app/assets/kernelpatch.ko`
  - KernelPatch 0.13.9（`d4c88d6`）から XZ3 4.9.186-perf+ カーネル向けにビルド。
    OPPO 4.9互換パッチ、XZ3 `.config`、fixmap ROページ書き込み修正、
    `kp_commit_su()` のseccomp修正を含みます。
  - ローカルパッチ系列、4.9 compatヘッダ、カーネルconfigは `app/kernelpatch/` に同梱。
    `app/build-kernelpatch.sh` でビルドできます。
- `app/native/armeabi-v7a/libghostlock.so`
  - 本リポジトリの `src/`（GhostLock 4.9 compatエンジン）からビルド。
  - `app/build-native.sh` が生成するgitignore対象のファイルであり、リポジトリにはコミットされません。

これらのバイナリを再配布する場合は、各プロジェクトのライセンス通知と
対応ソースの提供要件を満たしてください。
