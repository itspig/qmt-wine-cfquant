#!/usr/bin/env bash
set -Eeuo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DATA_DIR="${QMT_DATA_DIR:-/work}"
export WINEPREFIX="${WINEPREFIX:-$DATA_DIR/wineprefix}"
export WINEARCH="${WINEARCH:-wow64}"
export DISPLAY="${DISPLAY:-:99}"
export LANG="${LANG:-zh_CN.GBK}"
export LC_ALL="${LC_ALL:-zh_CN.GBK}"
export TZ="${TZ:-Asia/Shanghai}"

log() { printf '[qmt-wine] %s\n' "$*"; }
die() { printf '[qmt-wine] ERROR: %s\n' "$*" >&2; exit 1; }

[ -d "$WINEPREFIX/drive_c" ] || die "WINEPREFIX not found: $WINEPREFIX (mount a prepared QMT data directory at $DATA_DIR)"

if [ "${CFQUANT_WINE_FIX:-1}" = "1" ]; then
    patch_target="${CFQUANT_RUNTIME_PY:-$DATA_DIR/pack/python312/Lib/site-packages/cfquant/runtime_services.py}"
    [ -f "$patch_target" ] || die "CFQuant runtime_services.py not found: $patch_target"
    log "checking CFQuant Wine compatibility patch: $patch_target"
    python3 "$SCRIPT_DIR/reapply_cfquant_wine_fix.py" --path "$patch_target" --apply
fi

# X server (QMT uses a real X11 desktop; Xvfb is required in headless containers).
if ! pgrep -x Xvfb >/dev/null 2>&1; then
    rm -f "/tmp/.X${DISPLAY#:}-lock" "/tmp/.X11-unix/X${DISPLAY#:}" 2>/dev/null || true
    Xvfb "$DISPLAY" -screen 0 "${XVFB_SCREEN:-1440x900x24}" -nolisten tcp >"$DATA_DIR/xvfb.log" 2>&1 &
    for _ in $(seq 1 30); do
        [ -S "/tmp/.X11-unix/X${DISPLAY#:}" ] && break
        sleep 1
    done
    [ -S "/tmp/.X11-unix/X${DISPLAY#:}" ] || die "Xvfb failed to start on $DISPLAY"
fi

if ! pgrep -x openbox >/dev/null 2>&1; then
    openbox >"$DATA_DIR/openbox.log" 2>&1 &
    sleep 1
fi

if [ "${ENABLE_X11VNC:-1}" = "1" ] && ! pgrep -x x11vnc >/dev/null 2>&1; then
    x11vnc -display "$DISPLAY" -forever -shared -rfbport "${X11VNC_PORT:-5900}" -nopw >"$DATA_DIR/x11vnc.log" 2>&1 &
fi

QMT_PID=""
STOPPING=0
cleanup() {
    trap - TERM INT
    STOPPING=1
    for pid in ${QMT_PID:-} ${CFQUANT_PID:-}; do
        kill "$pid" 2>/dev/null || true
    done
}
trap cleanup TERM INT

if [ "${QMT_AUTOSTART:-1}" = "1" ]; then
    QMT_BAT="${QMT_BAT:-C:\\run_qmt.bat}"
    if ! pgrep -x XtItClient.exe >/dev/null 2>&1; then
        log "starting QMT: $QMT_BAT"
        (cd "$DATA_DIR" && WINEDEBUG="${WINEDEBUG:--all}" wine cmd /c "$QMT_BAT" >"$DATA_DIR/qmt_launch.log" 2>&1) &
        QMT_PID=$!
        for _ in $(seq 1 90); do
            pgrep -x XtItClient.exe >/dev/null 2>&1 && break
            sleep 2
        done
        if pgrep -x XtItClient.exe >/dev/null 2>&1; then
            log "QMT process is running; waiting ${QMT_STARTUP_WAIT_SECONDS:-45}s for login/strategy"
            sleep "${QMT_STARTUP_WAIT_SECONDS:-45}"
        else
            log "WARNING: QMT process did not appear; CFQuant may remain offline"
        fi
    fi
fi

if [ "${CFQUANT_AUTOSTART:-1}" = "1" ]; then
    CFQUANT_PYTHON="${CFQUANT_PYTHON:-C:\\Program Files\\Python312\\python.exe}"
    CFQUANT_CTL="${CFQUANT_CTL:-C:\\cfquant_ctl.py}"
    log "starting CFQuant: $CFQUANT_CTL"
    (cd "$DATA_DIR" && LANG=zh_CN.GBK LC_ALL=zh_CN.GBK wine "$CFQUANT_PYTHON" "$CFQUANT_CTL" start >"$DATA_DIR/cfquant_start.log" 2>&1) &
    CFQUANT_PID=$!
fi

log "startup sequence submitted; container will stay alive while QMT is running"

if [ -n "${QMT_PID:-}" ]; then
    wait "$QMT_PID" || true
    if [ "$STOPPING" = "1" ]; then
        log "stop signal received; QMT launcher stopped; exiting cleanly"
        exit 0
    fi
    log "QMT launcher exited unexpectedly; exiting so Docker can restart the container"
    exit 1
fi

while true; do
    sleep 3600 &
    wait $! || true
done
