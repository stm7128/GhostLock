# Security Policy

[English](SECURITY.md) | [Japanese](SECURITY.ja.md)

## Scope and Responsible Use

This repository contains security research code intended solely for authorized testing and research on devices you own or have explicit permission to test. Do not use this project against devices or systems without authorization.

## Reporting Issues

If you discover a security concern in this repository—such as accidentally committed secrets, signing keys, personal data, unsafe external network behavior, or unintended destructive operations—please report it privately to the repository maintainer rather than opening a public issue containing sensitive details.

When reporting, include:

- Affected file path(s) or component(s)
- A concise description of the concern and potential impact
- Suggested remediation, if known

## Repository Hygiene Notes

- Signing keys (`*.keystore`, `*.jks`), local build outputs (`build/`, `app/build/`), logs (`*.log`), and large extracted artifacts (`xz3/artifacts/`) are excluded via `.gitignore` and must not be committed.
- Third-party prebuilt binaries, where present, are documented in `THIRD_PARTY_NOTICES.md`.
- Do not include device serial numbers, LAN hostnames/IPs, local usernames, or personal paths in issues, logs, or pull requests.

## Research / Exploit Safety Notes

- This project performs temporary kernel-memory modification and loads a kernel module (`kernelpatch.ko`). It is intended only for owned devices or devices you are explicitly authorized to test.
- The XZ3 port does not unlock the bootloader or modify boot/system partitions; root and APatch disappear on reboot.
- Do not publish signing keys, `app/debug.keystore`, or test logs that may contain device-specific identifiers.
