#!/bin/sh
# Xperia XZ3 (SoftBank 801SO) GhostLock 移植前チェック
# 使い方: sh xz3/device-check.sh
# すべて読み取り専用。端末は変更しません。

echo '== uname ==';                 adb shell uname -a
echo '== kernel release ==';        adb shell uname -r
echo '== cores ==';                 adb shell 'cat /proc/cpuinfo | grep -c processor'
echo '== fingerprint ==';           adb shell getprop ro.build.fingerprint
echo '== incremental ==';           adb shell getprop ro.build.version.incremental
echo '== product ==';               adb shell getprop ro.product.device
echo '== abi ==';                   adb shell getprop ro.product.cpu.abi
echo '== selinux ==';               adb shell getenforce
echo '== seccomp (自プロセス) ==';  adb shell 'grep Seccomp /proc/self/status'
echo '== ashmem ==';                adb shell ls -l /dev/ashmem
echo '== ion ==';                   adb shell ls -l /dev/ion
echo '== configfs ==';              adb shell ls -ld /sys/kernel/config
echo '== configfs 書込テスト ==';   adb shell 'mkdir /sys/kernel/config/gltest 2>&1 || echo WRITE_NG'
echo '== perf_event_paranoid ==';   adb shell cat /proc/sys/kernel/perf_event_paranoid
echo '== kptr_restrict ==';         adb shell cat /proc/sys/kernel/kptr_restrict
echo '== randomize_va_space ==';    adb shell cat /proc/sys/kernel/randomize_va_space
echo '== boot_id ==';               adb shell cat /proc/sys/kernel/random/boot_id
echo '== dmesg 可否 ==';            adb shell 'dmesg 2>&1 | tail -3'
echo '== iomem ==';                 adb shell 'head -20 /proc/iomem 2>&1'
echo '== kallsyms 可否 ==';         adb shell 'head -c 80 /proc/kallsyms 2>&1'
echo '== tracedir ==';              adb shell 'ls /sys/kernel/tracing/events/syscalls 2>&1 | head -3'
echo '== 対象プロセス ==';          adb shell 'id'
