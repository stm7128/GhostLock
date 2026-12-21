# XZ3 analysis / verification tools

[English](README.md) | [Japanese](README.ja.md)

Small throwaway helpers used while porting GhostLock to the XZ3 4.9.186 kernel.
They are kept for reproducibility and are not required to build or run the app.

- `device-check.sh` — on-device capability/config probe
- `disasm.py`, `layout.py`, `tasks_off.py`, `dtb.py` — vmlinux/DTB/task_struct helpers
- `prefetch_map.c` — KASLR/prefetch experiment

Compiled binaries and Python caches are gitignored (`tools/bin/`, `__pycache__/`).
