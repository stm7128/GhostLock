# XZ3 解析・検証ツール

XZ3 4.9.186カーネルへGhostLockを移植する際に使用した小さな使い捨てツール群です。
再現性のために残しており、アプリのビルド・実行には不要です。

[English](README.md) | [日本語](README.ja.md)

- `device-check.sh` — 端末上の機能・設定確認
- `disasm.py`, `layout.py`, `tasks_off.py`, `dtb.py` — vmlinux/DTB/task_struct用ヘルパー
- `profile_verify.py` — ローカルのカーネル成果物からプロファイルのシンボル・オフセット・config・ハッシュを検証し、ゼロ`.bss`アンカー候補を走査
  （`python3 xz3/tools/profile_verify.py`、`analysis.kernel_sha256` は `--kernel-image` で検証）
- `prefetch_map.c` — KASLR/prefetch実験

コンパイル済みバイナリとPythonキャッシュはgitignore対象です（`tools/bin/`、`__pycache__/`）。
