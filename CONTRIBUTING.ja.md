# コントリビューション

関心を持っていただきありがとうございます。

[English](CONTRIBUTING.md) | [日本語](CONTRIBUTING.ja.md)

## スコープ

リポジトリはクリーン・最小・レビューしやすい状態を保ってください。

- `app/res/` と `app/src/com/ghostlock/xz3/ui/` の一般的なUI改善・リソース整理
- ドキュメントの正確性、ライセンス通知、リポジトリ衛生の修正
- 非破壊的なツール・一般的なメンテナンス

## ガイドライン

1. **変更を集中させる**: 無関係なリファクタリングやディレクトリの大幅な入れ替えを避ける。
2. **秘密情報・ローカル成果物をコミットしない**: `*.keystore`、`*.jks`、`*.idsig`、`build/`、`app/build/`、`*.log`、`xz3/artifacts/` はコミット禁止。
3. **改行コードを守る**: `.gitattributes` に従う（既定LF、`*.ps1` / `*.bat` はCRLF）。
4. **通知を更新する**: 第三者コンポーネントを追加・更新した場合は `THIRD_PARTY_NOTICES.md` と `LICENSE` を最新化する。
5. **検証内容を記載する**: PRでは実施したチェックやUI確認、未確認事項を記載する。

## ビルドと検証

PR作成前の一般的なチェック:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File app/build-all.ps1
# Linux/macOS/WSL:
./app/build-all.sh
```

依存関係と個別ビルド手順は [`BUILDING.ja.md`](BUILDING.ja.md) を参照してください。

- `apksigner verify` が成功することを確認。
- UI変更時は `app/res/` のMD2 DarkリソースでAPKがビルドでき、
  `MainActivity` のワンショットフローが維持されていることを確認。
- ヘルパー/KernelPatch変更時は `app/build-native.sh` または
  `app/build-kernelpatch.sh` を実行し、成果物のSHA-256を記載。
- エクスプロイト/安定性経路を変更した場合は `xz3/stability-test.sh` を
  適切な `ITERATIONS` / `DWELL` で実行し、結果を報告。

## コードスタイル

- Android UIリソース: 標準的な命名（`bg_*`, `color_*`, `text_*`, `btn_*`）に従い、
  ユーザー向け文字列は `strings.xml` に置く。
- Java UIクラス: プレゼンテーションと処理を `UiState` / `AppActions` で分離し、
  API 29+で不要な外部依存を持ち込まない。
