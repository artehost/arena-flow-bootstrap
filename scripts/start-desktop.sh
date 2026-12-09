#!/usr/bin/env bash
# ==============================================================================
# start-desktop.sh — Desktop noVNC untuk login Google Flow (kit v1.3)
#   Xvfb :99  +  openbox (window manager)  +  x11vnc 127.0.0.1:5900  +  websockify 0.0.0.0:6080
#
# WAJIB dijalankan lewat tool `start_process` (bukan bash &), name: "Login Google (Remote Chrome)",
# agar port 6080 terdeteksi sebagai Live Preview Arena.
#
# AMAN BERDAMPINGAN dengan browser bawaan Arena (Xvfb :0, x11vnc :21211 -viewonly, websockify :21210):
# semua pengecekan & restart berbasis DISPLAY / PORT — TIDAK PERNAH pkill/pgrep berdasarkan nama proses.
#
# Diadaptasi dari github.com/godotomo/arena-novnc (heartbeat, redirect, supervisor, openbox) + hasil audit:
#   - websockify --heartbeat=10  -> koneksi tidak dianggap idle oleh proxy preview
#   - openbox                    -> fokus keyboard & dialog Chrome terkelola
#   - supervisor tiap 10 dtk     -> komponen yang mati dinyalakan lagi otomatis
#   - mode password VNC otomatis bila /home/user/.vnc/passwd ada (dipakai start-tunnel.sh)
# ==============================================================================
set -u
export PATH="/home/user/tools/bin:/usr/local/bin:/usr/bin:/bin:${PATH:-}"
export DISPLAY=":99"
export XDG_CONFIG_HOME="/home/user/.xdg-config"   # ~/.config kadang read-only di sandbox
mkdir -p "$XDG_CONFIG_HOME" /tmp/desktop

DISP_NUM=99
VNC_PORT=5900
WEB_PORT="${NOVNC_PORT:-6080}"
PASSFILE="/home/user/.vnc/passwd"
if [ -f /home/user/tools/novnc/vnc.html ]; then NOVNC_WEB=/home/user/tools/novnc
elif [ -f /usr/share/novnc/vnc.html ]; then NOVNC_WEB=/usr/share/novnc
else NOVNC_WEB=/home/user/tools/sysroot/usr/share/novnc; fi

log() { echo "[desktop $(date +%H:%M:%S)] $*"; }
port_up()  { ss -ltnH "sport = :$1" 2>/dev/null | grep -q .; }
port_pid() { ss -ltnpH "sport = :$1" 2>/dev/null | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2; }
x_up() {
  local lock="/tmp/.X${DISP_NUM}-lock" pid
  [ -S "/tmp/.X11-unix/X${DISP_NUM}" ] && [ -f "$lock" ] || return 1
  pid="$(tr -d ' ' < "$lock" 2>/dev/null)"; [ -n "$pid" ] && kill -0 "$pid" 2>/dev/null
}
pid_alive() { [ -f "$1" ] && kill -0 "$(cat "$1")" 2>/dev/null; }

start_x() {
  x_up && return 0
  rm -f "/tmp/.X${DISP_NUM}-lock" "/tmp/.X11-unix/X${DISP_NUM}"
  Xvfb ":${DISP_NUM}" -screen 0 1920x1080x24 -ac -nolisten tcp >/tmp/desktop/xvfb.log 2>&1 &
  for _ in $(seq 1 20); do x_up && { log "Xvfb :${DISP_NUM} up"; return 0; }; sleep 0.25; done
  log "PERINGATAN: Xvfb :${DISP_NUM} belum siap (lihat /tmp/desktop/xvfb.log)"
}

wm_on_display() {   # openbox yang SUDAH jalan di :99 (mis. sisa instance sebelumnya) — dicek via environ, bukan nama saja
  local p
  for p in $(pgrep -x openbox 2>/dev/null); do
    tr '\0' '\n' < "/proc/$p/environ" 2>/dev/null | grep -qx "DISPLAY=:${DISP_NUM}" && { echo "$p"; return 0; }
  done
  return 1
}

start_wm() {
  pid_alive /tmp/desktop/openbox.pid && return 0
  command -v openbox >/dev/null 2>&1 || { log "openbox tidak terpasang — lanjut tanpa WM"; return 0; }
  local existing; existing="$(wm_on_display)" && { echo "$existing" > /tmp/desktop/openbox.pid; log "openbox sudah ada (pid $existing)"; return 0; }
  openbox --sm-disable >/tmp/desktop/openbox.log 2>&1 &
  echo $! > /tmp/desktop/openbox.pid
  log "openbox up (pid $(cat /tmp/desktop/openbox.pid))"
}

start_vnc() {
  port_up "$VNC_PORT" && return 0
  local auth=(-nopw)
  [ -f "$PASSFILE" ] && auth=(-rfbauth "$PASSFILE")
  x11vnc -display ":${DISP_NUM}" -localhost -rfbport "$VNC_PORT" -forever -shared "${auth[@]}" \
         -xkb -noshm -quiet >/tmp/desktop/x11vnc.log 2>&1 &
  for _ in $(seq 1 20); do port_up "$VNC_PORT" && { log "x11vnc 127.0.0.1:${VNC_PORT} up ($( [ -f "$PASSFILE" ] && echo 'PASSWORD' || echo 'tanpa password, localhost-only'))"; return 0; }; sleep 0.25; done
  log "PERINGATAN: x11vnc belum listen (lihat /tmp/desktop/x11vnc.log)"
}

start_web() {
  port_up "$WEB_PORT" && return 0
  websockify --heartbeat=10 --web="$NOVNC_WEB" "0.0.0.0:${WEB_PORT}" "127.0.0.1:${VNC_PORT}" \
             >/tmp/desktop/websockify.log 2>&1 &
  for _ in $(seq 1 20); do port_up "$WEB_PORT" && { log "websockify 0.0.0.0:${WEB_PORT} up (web=${NOVNC_WEB}, heartbeat 10s)"; return 0; }; sleep 0.25; done
  log "PERINGATAN: websockify belum listen (lihat /tmp/desktop/websockify.log)"
}

# Urutan: websockify secepat mungkin (agar start_process mendeteksi port 6080 di jendela startup),
# lalu Xvfb/openbox/x11vnc. noVNC akan reconnect otomatis begitu x11vnc siap.
start_web
start_x
start_wm
start_vnc
log "SIAP — Xvfb:$(x_up && echo ok || echo -) openbox:$(pid_alive /tmp/desktop/openbox.pid && echo ok || echo -) x11vnc:$(port_up $VNC_PORT && echo ok || echo -) websockify:$(port_up $WEB_PORT && echo ok || echo -)"

# Supervisor
while true; do
  sleep 10
  x_up                           || { log "Xvfb mati -> restart";       start_x; }
  pid_alive /tmp/desktop/openbox.pid || { log "openbox mati -> restart"; start_wm; }
  port_up "$VNC_PORT"            || { log "x11vnc mati -> restart";     start_vnc; }
  port_up "$WEB_PORT"            || { log "websockify mati -> restart"; start_web; }
done
