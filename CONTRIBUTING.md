# Contributing

[English](CONTRIBUTING.md) | [Japanese](CONTRIBUTING.ja.md)

Thank you for your interest in contributing.

## Scope

Contributions should keep the repository clean, minimal, and easy to review:

- General UI improvements and resource organization under `app/res/` and `app/src/com/ghostlock/xz3/ui/`
- Documentation accuracy, licensing notices, and repository hygiene fixes
- Non-destructive tooling and general maintenance

## Guidelines

1. **Keep changes focused**: Avoid unrelated refactoring or directory churn.
2. **Do not commit secrets or local artifacts**: Never commit `*.keystore`, `*.jks`, `*.idsig`, `build/`, `app/build/`, `*.log`, or `xz3/artifacts/`.
3. **Respect line endings**: This repository uses `.gitattributes` (LF by default; CRLF for `*.ps1` / `*.bat`).
4. **Update notices when relevant**: If adding or updating third-party components, keep `THIRD_PARTY_NOTICES.md` and `LICENSE` notices accurate.
5. **Describe verification**: In pull requests, note what checks or UI verifications were performed and what was not tested.

## Build and Verification

Typical checks before opening a pull request:

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File app/build-all.ps1
# Linux/macOS/WSL:
./app/build-all.sh
```

See [`BUILDING.md`](BUILDING.md) for dependencies and individual build steps.

- Verify `apksigner verify` succeeds.
- For UI changes, confirm the APK builds with the MD2 Dark resources under
  `app/res/` and that `MainActivity` still preserves the one-shot flow.
- For helper/KernelPatch changes, run `app/build-native.sh` or
  `app/build-kernelpatch.sh` and note the resulting SHA-256.
- If you touch the exploit/stability path, run `xz3/stability-test.sh` with an
  appropriate `ITERATIONS`/`DWELL` and report the result.

## Code Style

- Android UI resources: Follow standard Android XML naming (`bg_*`, `color_*`, `text_*`, `btn_*`) and keep user-facing strings in `strings.xml`.
- Java UI classes: Keep presentation logic separated from application actions via `UiState` and `AppActions` interfaces; target API 29+ without unnecessary external dependencies.
