#!/usr/bin/env bash
# XZ3 GhostLock continuous reliability test.
# Runs: reboot -> wait ADB -> clear log -> app autorun -> wait exit -> verify -> dwell.
# Requires: WSL/Linux with ssh to the host that owns the XZ3 USB connection.
# Usage:
#   ITERATIONS=5 DWELL=300 ./xz3/stability-test.sh
# Environment:
#   SSH_BIN, HOST, SERIAL, APK, ITERATIONS, DWELL, INSTALL_APK, WAIT_SECONDS
set -u

# By default adb is executed locally. To drive a device attached to another
# machine, set HOST=user@host (and optionally SSH_BIN=ssh).
SSH_BIN="${SSH_BIN:-ssh}"
HOST="${HOST:-}"
SERIAL="${SERIAL:-}"
ITERATIONS="${ITERATIONS:-5}"
DWELL="${DWELL:-300}"
INSTALL_APK="${INSTALL_APK:-1}"
WAIT_SECONDS="${WAIT_SECONDS:-180}"
ROOT_DIR="$(cd "$(dirname "$0")/.." && pwd)"
APK="${APK:-$ROOT_DIR/app/build/XZ3GhostLock-debug.apk}"
OUT="${OUT:-$ROOT_DIR/xz3/stability-results-$(date +%Y%m%d-%H%M%S).log}"

remote() {
    if [ -n "$HOST" ]; then
        "$SSH_BIN" -n -o BatchMode=yes "$HOST" "$1"
    else
        bash -c "$1"
    fi
}

log() {
    echo "[$(date +%H:%M:%S)] $*" | tee -a "$OUT"
}

device_online() {
    if [ -n "$SERIAL" ]; then
        remote 'adb devices' 2>/dev/null | tr -d '\r' | grep -qE "^${SERIAL}[[:space:]]+device$"
    else
        remote 'adb devices' 2>/dev/null | tr -d '\r' | grep -qE "[[:space:]]device$"
    fi
}

wait_device() {
    local limit="${1:-$WAIT_SECONDS}" waited=0
    while [ "$waited" -lt "$limit" ]; do
        if device_online; then
            return 0
        fi
        sleep 3
        waited=$((waited + 3))
    done
    return 1
}

wait_boot_completed() {
    local limit="${1:-$WAIT_SECONDS}" waited=0
    while [ "$waited" -lt "$limit" ]; do
        if device_online; then
            local booted
            booted="$(remote 'adb shell getprop sys.boot_completed' 2>/dev/null | tr -d '\r')"
            if [ "$booted" = "1" ]; then
                return 0
            fi
        fi
        sleep 3
        waited=$((waited + 3))
    done
    return 1
}

wait_device_offline() {
    local limit=60 waited=0
    while [ "$waited" -lt "$limit" ]; do
        if ! device_online; then
            return 0
        fi
        sleep 2
        waited=$((waited + 2))
    done
    return 1
}

get_uptime_sec() {
    remote 'adb shell cat /proc/uptime' 2>/dev/null | awk '{print int($1)}'
}

run_one_iteration() {
    local iter="$1"
    local exit_code="timeout"
    local slide="none"
    local kp_id="no"
    local modules="no"
    local oom="unknown"
    local dwell_reboot="no"
    local dwell_uptime="0"
    local logs=""
    local waited=0

    log "=== iteration $iter/$ITERATIONS: reboot ==="
    if [ -n "$HOST" ]; then
        timeout 10 "$SSH_BIN" -n -o BatchMode=yes "$HOST" 'adb reboot' >/dev/null 2>&1 || true
    else
        timeout 10 adb reboot >/dev/null 2>&1 || true
    fi
    sleep 3
    wait_device_offline || true
    if ! wait_device || ! wait_boot_completed; then
        log "iteration $iter: device did not finish booting"
        echo "iter=$iter exit=no_device slide=none kp=no modules=no oom=unknown dwell_reboot=yes uptime=0"
        return 1
    fi
    sleep 5

    if [ "$INSTALL_APK" = "1" ] && [ "$iter" = "1" ]; then
        log "installing APK: $APK"
        if [ -n "$HOST" ]; then
            "$SSH_BIN" -o BatchMode=yes "$HOST" 'cat > /tmp/XZ3GhostLock.apk' < "$APK"
            remote 'adb push /tmp/XZ3GhostLock.apk /data/local/tmp/XZ3GhostLock.apk' >/dev/null
            remote 'rm -f /tmp/XZ3GhostLock.apk' >/dev/null 2>&1 || true
        else
            adb push "$APK" /data/local/tmp/XZ3GhostLock.apk >/dev/null
        fi
        remote 'adb shell pm install -r /data/local/tmp/XZ3GhostLock.apk' >>"$OUT" 2>&1
    fi

    remote 'adb logcat -c' >/dev/null 2>&1
    remote 'adb shell am start -n com.ghostlock.xz3/.MainActivity --ez autorun true' >/dev/null 2>&1

    while [ "$waited" -lt "$WAIT_SECONDS" ]; do
        logs="$(remote 'adb logcat -d | grep GhostLock' 2>/dev/null)"
        if echo "$logs" | grep -q '\[app\] one-shot result exit='; then
            exit_code="$(echo "$logs" | grep '\[app\] one-shot result exit=' | tail -1 | sed 's/.*exit=//')"
            break
        fi
        if ! device_online; then
            exit_code="rebooted_during_run"
            break
        fi
        sleep 2
        waited=$((waited + 2))
    done

    slide="$(echo "$logs" | grep '\[+\] kaslr slide ' | tail -1 | sed 's/.*slide //;s/ .*//')"
    [ -n "$slide" ] || slide="none"

    if [ "$exit_code" = "0" ]; then
        kp_id="$(remote 'adb shell "/system/bin/kp -c id"' 2>/dev/null | tr -d '\r' | head -1)"
        if echo "$kp_id" | grep -q 'uid=0'; then kp_id="yes"; else kp_id="no"; fi
        if remote 'adb shell "grep -q kernelpatch /proc/modules"' 2>/dev/null; then modules="yes"; else modules="no"; fi
        local pids p vals=""
        pids="$(remote 'adb shell pidof apd' 2>/dev/null | tr -d '\r')"
        for p in $pids; do
            local v
            v="$(remote "adb shell cat /proc/$p/oom_score_adj" 2>/dev/null | tr -d '\r')"
            [ -n "$v" ] && vals="${vals}${v},"
        done
        oom="${vals%,}"
        [ -n "$oom" ] || oom="no_apd"
    fi

    if [ "$exit_code" = "0" ] && [ "$DWELL" -gt 0 ]; then
        log "iteration $iter: dwell ${DWELL}s (checking for spontaneous reboot)"
        local start_up
        start_up="$(get_uptime_sec)"
        local elapsed=0
        while [ "$elapsed" -lt "$DWELL" ]; do
            sleep 5
            elapsed=$((elapsed + 5))
            if ! device_online; then
                dwell_reboot="yes"
                break
            fi
            local now_up
            now_up="$(get_uptime_sec)"
            if [ -n "$now_up" ] && [ "$now_up" -lt "$start_up" ]; then
                dwell_reboot="yes"
                break
            fi
        done
        dwell_uptime="$(get_uptime_sec)"
    fi

    log "iteration $iter: exit=$exit_code slide=$slide kp_root=$kp_id kernelpatch=$modules apd_oom=$oom dwell_reboot=$dwell_reboot uptime=$dwell_uptime"
    echo "iter=$iter exit=$exit_code slide=$slide kp=$kp_id modules=$modules oom=$oom dwell_reboot=$dwell_reboot uptime=$dwell_uptime"
    [ "$exit_code" = "0" ] && [ "$dwell_reboot" = "no" ]
}

log "XZ3 stability test: iterations=$ITERATIONS dwell=${DWELL}s apk=$APK"
if ! wait_device 60; then
    log "device not online at start; unlock/approve USB debugging and retry"
    exit 2
fi

pass=0
for i in $(seq 1 "$ITERATIONS"); do
    if run_one_iteration "$i"; then
        pass=$((pass + 1))
    fi
done
log "=== summary: $pass/$ITERATIONS iterations passed (exit=0 and no reboot during dwell) ==="
log "results saved to $OUT"
[ "$pass" -eq "$ITERATIONS" ]
