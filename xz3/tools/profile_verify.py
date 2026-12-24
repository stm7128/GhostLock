#!/usr/bin/env python3
"""Verify an XZ3 GhostLock profile against local kernel artifacts.

Inspired by Sesame's facts-only profile extractor: the tool checks symbol
addresses, layout consistency, ELF .bss bounds, zero-anchor candidates, and
available image hashes instead of trusting hand-maintained profile values.

Usage:
  python3 xz3/tools/profile_verify.py [--profile PATH] [--kallsyms PATH]
      [--config PATH] [--elf PATH] [--boot-image PATH] [--kernel-image PATH]
"""

from __future__ import annotations

import argparse
import hashlib
import json
import struct
import sys
from pathlib import Path

REPO_ROOT = Path(__file__).resolve().parents[2]
DEFAULT_PROFILE = REPO_ROOT / "profiles" / "akatsuki-sbm-52.1.D.0.382.conf"
DEFAULT_KALLSYMS = REPO_ROOT / "xz3" / "artifacts" / "kernel" / "kallsyms.json"
DEFAULT_CONFIG = REPO_ROOT / "xz3" / "artifacts" / "kernel" / "kernel.config"
DEFAULT_ELF = REPO_ROOT / "xz3" / "artifacts" / "kernel" / "vmlinux.elf"
DEFAULT_BOOT = REPO_ROOT / "xz3" / "artifacts" / "boot" / "boot_X-FLASH-ALL-B6B5.sin"

# profile address key -> (kallsyms symbol, addend)
ADDRESS_SYMBOLS = {
    "address.init_task": ("init_task", 0),
    "address.pi_task": ("init_task", 0),
    "address.init_cred": ("init_cred", 0),
    "address.ashmem_fops": ("ashmem_fops", 0),
    "address.ashmem_misc_fops": ("ashmem_misc", 0x10),
    "address.ashmem_open": ("ashmem_open", 0),
    "address.ashmem_release": ("ashmem_release", 0),
    "address.ashmem_ioctl": ("ashmem_ioctl", 0),
    "address.ashmem_mmap": ("ashmem_mmap", 0),
    "address.configfs_read_file": ("configfs_read_file", 0),
    "address.configfs_write_file": ("configfs_write_file", 0),
    "address.selinux_enforcing": ("selinux_enforcing", 0),
    "analysis.kernel_image_base": ("_text", 0),
    "address.leak_text_anchor": ("ashmem_ioctl", 0),
    "address.leak_value": ("ashmem_fops", 0x48),
}

REQUIRED_CONFIG = {
    "CONFIG_ARM64_VA_BITS": "39",
    "CONFIG_RANDOMIZE_BASE": "y",
    "CONFIG_SECURITY_SELINUX": "y",
    "CONFIG_PERF_EVENTS": "y",
}

DISABLED_CONFIG = [
    "CONFIG_DEBUG_SPINLOCK",
    "CONFIG_DEBUG_LOCK_ALLOC",
    "CONFIG_PROVE_LOCKING",
]


class Report:
    def __init__(self) -> None:
        self.failures = 0
        self.warnings = 0

    def ok(self, msg: str) -> None:
        print(f"[ok]   {msg}")

    def fail(self, msg: str) -> None:
        self.failures += 1
        print(f"[FAIL] {msg}")

    def warn(self, msg: str) -> None:
        self.warnings += 1
        print(f"[warn] {msg}")

    def info(self, msg: str) -> None:
        print(f"[info] {msg}")


def parse_conf(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    for lineno, raw in enumerate(path.read_text(encoding="utf-8").splitlines(), 1):
        line = raw.strip()
        if not line or line.startswith("#"):
            continue
        if "=" not in line:
            raise ValueError(f"{path}:{lineno}: expected key=value")
        key, value = line.split("=", 1)
        values[key.strip()] = value.strip()
    return values


def parse_int(conf: dict[str, str], key: str) -> int | None:
    raw = conf.get(key)
    if raw is None:
        return None
    try:
        return int(raw, 0)
    except ValueError:
        return None


def sha256_file(path: Path) -> str:
    h = hashlib.sha256()
    with path.open("rb") as f:
        for chunk in iter(lambda: f.read(1024 * 1024), b""):
            h.update(chunk)
    return h.hexdigest()


def parse_elf_sections(path: Path) -> dict[str, dict[str, int]]:
    data = path.read_bytes()
    if len(data) < 64 or data[:4] != b"\x7fELF" or data[4] != 2 or data[5] != 1:
        raise ValueError(f"{path}: not a little-endian ELF64 file")
    e_shoff = struct.unpack_from("<Q", data, 0x28)[0]
    e_shentsize = struct.unpack_from("<H", data, 0x3A)[0]
    e_shnum = struct.unpack_from("<H", data, 0x3C)[0]
    e_shstrndx = struct.unpack_from("<H", data, 0x3E)[0]
    raw_sections = []
    for i in range(e_shnum):
        off = e_shoff + i * e_shentsize
        fields = struct.unpack_from("<IIQQQQIIQQ", data, off)
        raw_sections.append(fields)
    shstr = raw_sections[e_shstrndx]
    strtab = data[shstr[4] : shstr[4] + shstr[5]]

    def section_name(name_off: int) -> str:
        end = strtab.find(b"\0", name_off)
        if end < 0:
            end = len(strtab)
        return strtab[name_off:end].decode("utf-8", errors="replace")

    sections: dict[str, dict[str, int]] = {}
    for fields in raw_sections:
        name_off, sh_type, sh_flags, sh_addr, sh_offset, sh_size = fields[:6]
        name = section_name(name_off)
        if name:
            sections[name] = {
                "type": sh_type,
                "flags": sh_flags,
                "addr": sh_addr,
                "offset": sh_offset,
                "size": sh_size,
            }
    return sections


def parse_kernel_config(path: Path) -> dict[str, str]:
    values: dict[str, str] = {}
    for raw in path.read_text(encoding="utf-8", errors="replace").splitlines():
        line = raw.strip()
        if not line:
            continue
        if line.startswith("# CONFIG_"):
            # "# CONFIG_FOO is not set"
            parts = line.split()
            if len(parts) >= 2 and parts[0] == "#" and parts[2:4] == ["is", "not"]:
                values[parts[1]] = "n"
            continue
        if line.startswith("#") or "=" not in line:
            continue
        key, value = line.split("=", 1)
        values[key] = value
    return values


def next_symbol(symbols_sorted: list[tuple[int, str]], addr: int) -> tuple[int, str] | None:
    lo, hi = 0, len(symbols_sorted)
    while lo < hi:
        mid = (lo + hi) // 2
        if symbols_sorted[mid][0] <= addr:
            lo = mid + 1
        else:
            hi = mid
    return symbols_sorted[lo] if lo < len(symbols_sorted) else None


def main(argv: list[str]) -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--profile", type=Path, default=DEFAULT_PROFILE)
    parser.add_argument("--kallsyms", type=Path, default=DEFAULT_KALLSYMS)
    parser.add_argument("--config", type=Path, default=DEFAULT_CONFIG)
    parser.add_argument("--elf", type=Path, default=DEFAULT_ELF)
    parser.add_argument("--boot-image", type=Path, default=DEFAULT_BOOT)
    parser.add_argument("--kernel-image", type=Path, default=None)
    args = parser.parse_args(argv)

    report = Report()
    conf = parse_conf(args.profile)
    report.info(f"profile {conf.get('profile.target', '<unknown>')}")

    kallsyms: dict[str, int] = {}
    symbols_sorted: list[tuple[int, str]] = []
    if args.kallsyms.exists():
        kallsyms = json.loads(args.kallsyms.read_text(encoding="utf-8"))
        symbols_sorted = sorted((addr, name) for name, addr in kallsyms.items())
    else:
        report.fail(f"kallsyms not found: {args.kallsyms}")

    # 1. Address -> symbol mapping
    if kallsyms:
        for key, (symbol, addend) in ADDRESS_SYMBOLS.items():
            value = parse_int(conf, key)
            if value is None:
                report.warn(f"{key} is absent")
                continue
            if symbol not in kallsyms:
                report.fail(f"{key}: kallsyms symbol {symbol} not found")
                continue
            expected = kallsyms[symbol] + addend
            if value == expected:
                suffix = f" + 0x{addend:x}" if addend else ""
                report.ok(f"{key} = {symbol}{suffix} (0x{value:x})")
            else:
                report.fail(
                    f"{key} = 0x{value:x}, expected {symbol}{'+0x%x' % addend if addend else ''} = 0x{expected:x}"
                )

        # leak_sink must lie inside random_table .. next symbol
        leak_sink = parse_int(conf, "address.leak_sink")
        if leak_sink is not None and "random_table" in kallsyms:
            base = kallsyms["random_table"]
            nxt = next_symbol(symbols_sorted, base)
            if nxt is None:
                report.fail("cannot determine end of random_table")
            else:
                end = nxt[0]
                if base <= leak_sink < end and (leak_sink & 7) == 0:
                    report.ok(
                        f"address.leak_sink = random_table + 0x{leak_sink - base:x} "
                        f"(within 0x{end - base:x} bytes)"
                    )
                else:
                    report.fail(
                        f"address.leak_sink 0x{leak_sink:x} is outside random_table "
                        f"[0x{base:x}, 0x{end:x}) or unaligned"
                    )

    # 2. Layout consistency
    real_cred = parse_int(conf, "offset.task_real_cred")
    cred = parse_int(conf, "offset.task_cred")
    comm = parse_int(conf, "offset.task_comm")
    if real_cred is not None and cred is not None and comm is not None:
        if real_cred + 8 == cred and cred + 8 == comm:
            report.ok(f"credential offsets contiguous: real_cred/cred/comm = 0x{real_cred:x}/0x{cred:x}/0x{comm:x}")
        else:
            report.fail(
                f"credential offsets not contiguous: real_cred=0x{real_cred:x} cred=0x{cred:x} comm=0x{comm:x}"
            )
    for key in [
        "offset.task_tasks",
        "offset.task_real_cred",
        "offset.task_cred",
        "offset.task_comm",
        "offset.task_pid",
        "offset.task_prio",
        "offset.task_usage",
        "offset.task_seccomp",
        "offset.task_pi_zero",
        "offset.task_pi_zero_end",
        "offset.task_pi_blocked_on",
    ]:
        value = parse_int(conf, key)
        if value is None:
            continue
        if value >= 0x2000 or (value & 3):
            report.fail(f"{key} = 0x{value:x} is out of range or unaligned")
    task_usage = parse_int(conf, "offset.task_usage")
    if task_usage is not None:
        report.ok(f"offset.task_usage = 0x{task_usage:x}")
    image_base = parse_int(conf, "address.kernel_image_base")
    if image_base is not None and "analysis.kernel_size" in conf:
        report.ok(
            f"kernel image base 0x{image_base:x}, size {conf.get('analysis.kernel_size')}"
        )

    # 3. ELF section bounds + zero anchor candidate
    if args.elf.exists():
        try:
            sections = parse_elf_sections(args.elf)
        except ValueError as exc:
            report.fail(str(exc))
            sections = {}
        bss = sections.get(".bss")
        bss_start = bss["addr"] if bss else 0
        bss_size = bss["size"] if bss else 0
        if bss:
            report.ok(f"ELF .bss = [0x{bss_start:x}, 0x{bss_start + bss_size:x}) size 0x{bss_size:x}")
        else:
            report.warn("ELF has no .bss section")
        se = parse_int(conf, "address.selinux_enforcing")
        if se is not None:
            containing = None
            for name, sec in sections.items():
                if sec["addr"] <= se < sec["addr"] + sec["size"]:
                    containing = (name, sec)
                    break
            if containing is None:
                report.fail(f"selinux_enforcing 0x{se:x} is not inside any ELF section")
            else:
                name, sec = containing
                if sec["flags"] & 0x1:  # SHF_WRITE
                    report.ok(f"selinux_enforcing 0x{se:x} is in writable section {name}")
                else:
                    report.fail(f"selinux_enforcing 0x{se:x} is in non-writable section {name}")
        if kallsyms:
            candidates = []
            for addr, name in symbols_sorted:
                if name.startswith("zeroes") or name == "zeroes.46856":
                    nxt = next_symbol(symbols_sorted, addr)
                    size = (nxt[0] - addr) if nxt else 0
                    if size >= 0x20:
                        in_bss = bss_start <= addr < bss_start + bss_size
                        candidates.append((addr, size, name, in_bss))
            for addr, size, name, in_bss in candidates[:10]:
                suffix = " (in .bss)" if in_bss else " (outside .bss)"
                report.ok(f"zero-anchor candidate {name} @ 0x{addr:x} size 0x{size:x}{suffix}")
            if not candidates:
                report.info("no zeroes.* anchor candidate found")
    else:
        report.warn(f"ELF not found: {args.elf}")

    # 4. Kernel config facts
    if args.config.exists():
        cfg = parse_kernel_config(args.config)
        for key, expected in REQUIRED_CONFIG.items():
            actual = cfg.get(key, "<missing>")
            if actual == expected:
                report.ok(f"{key}={actual}")
            else:
                report.fail(f"{key}={actual}, expected {expected}")
        for key in DISABLED_CONFIG:
            actual = cfg.get(key, "n")
            if actual in ("n", "<missing>"):
                report.ok(f"{key} disabled ({actual})")
            else:
                report.warn(f"{key}={actual} (lock layout assumptions may change)")
    else:
        report.warn(f"kernel config not found: {args.config}")

    # 5. Hashes
    if args.boot_image.exists() and conf.get("analysis.boot_sha256"):
        actual = sha256_file(args.boot_image)
        expected = conf["analysis.boot_sha256"]
        if actual == expected:
            report.ok(f"analysis.boot_sha256 matches {args.boot_image.name}")
        else:
            report.fail(
                f"analysis.boot_sha256 mismatch: profile={expected} actual={actual}"
            )
    else:
        report.info("boot image hash check skipped (missing image or profile hash)")

    if args.kernel_image is not None:
        if not args.kernel_image.exists():
            report.fail(f"kernel image not found: {args.kernel_image}")
        elif conf.get("analysis.kernel_sha256"):
            actual = sha256_file(args.kernel_image)
            expected = conf["analysis.kernel_sha256"]
            if actual == expected:
                report.ok(f"analysis.kernel_sha256 matches {args.kernel_image.name}")
            else:
                report.fail(
                    f"analysis.kernel_sha256 mismatch: profile={expected} actual={actual}"
                )
        else:
            report.warn("profile has no analysis.kernel_sha256")
    else:
        report.info("kernel image hash check skipped (pass --kernel-image to verify)")

    print(
        f"\nSummary: {report.failures} failure(s), {report.warnings} warning(s)"
    )
    return 1 if report.failures else 0


if __name__ == "__main__":
    sys.exit(main(sys.argv[1:]))
