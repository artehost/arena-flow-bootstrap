#!/usr/bin/env bash
# ==============================================================================
# start-tunnel.sh — JALUR CADANGAN login (kit v1.3): Cloudflare Quick Tunnel ke noVNC
#
# Kapan dipakai: panel Preview port 6080 macet ("Waking the sandbox…") atau klik/ketik tidak
# masuk lewat Preview Arena. Tunnel memberi URL https://*.trycloudflare.com yang dibuka di TAB
# BROWSER BIASA (bukan panel Arena) — tidak melewati proxy e2b ber-token.
#
# KEAMANAN: URL tunnel PUBLIK. Karena itu skrip ini SELALU memasang password VNC acak
# (x11vnc -rfbauth). Password dicetak sekali ke stdout untuk diberikan ke user.
# Matikan segera setelah login:  start-tunnel.sh stop
#
# Jalankan lewat `start_process` (name: "Tunnel Login (cadangan)"), butuh start-desktop.sh aktif.
# ==============================================================================
set -u
export PATH="/home/user/tools/bin:/usr/local/bin:/usr/bin:/bin:${PATH:-}"
PASSFILE="/home/user/.vnc/passwd"
WEB_PORT="${NOVNC_PORT:-6080}"
VNC_PORT=5900
CF=/home/user/tools/bin/cloudflared
port_pid() { ss -ltnpH "sport = :$1" 2>/dev/null | grep -o 'pid=[0-9]*' | head -1 | cut -d= -f2; }
restart_vnc() {   # supervisor start-desktop.sh menyalakan ulang x11vnc ≤10 dtk dengan/ tanpa password
  local p; p="$(port_pid "$VNC_PORT")"; [ -n "$p" ] && kill "$p" 2>/dev/null
  for _ in $(seq 1 30); do sleep 0.5; [ -n "$(port_pid "$VNC_PORT")" ] && return 0; done
  echo "PERINGATAN: x11vnc belum kembali — pastikan start-desktop.sh berjalan" >&2
}

if [ "${1:-}" = "stop" ]; then
  [ -f /tmp/desktop/cloudflared.pid ] && kill "$(cat /tmp/desktop/cloudflared.pid)" 2>/dev/null
  rm -f /tmp/desktop/cloudflared.pid "$PASSFILE"
  restart_vnc
  echo "Tunnel dimatikan, password VNC dihapus (kembali ke mode localhost-only)."
  exit 0
fi

[ -n "$(port_pid "$WEB_PORT")" ] || { echo "noVNC (port ${WEB_PORT}) belum jalan — start_process start-desktop.sh dulu." >&2; exit 1; }

if [ ! -x "$CF" ]; then
  echo "Mengunduh cloudflared..."
  curl -fsSL -o "$CF" https://github.com/cloudflare/cloudflared/releases/latest/download/cloudflared-linux-amd64 && chmod +x "$CF" \
    || { echo "Gagal mengunduh cloudflared." >&2; exit 1; }
fi

# Password VNC acak 8 karakter (batas protokol VNC = 8)
mkdir -p /home/user/.vnc /tmp/desktop
PASS="$(tr -dc 'A-HJ-NP-Za-km-z2-9' </dev/urandom | head -c 8)"
x11vnc -storepasswd "$PASS" "$PASSFILE" >/dev/null 2>&1
chmod 600 "$PASSFILE"
restart_vnc

"$CF" tunnel --url "http://127.0.0.1:${WEB_PORT}" --no-autoupdate --protocol http2 --edge-ip-version 4 \
      >/tmp/desktop/cloudflared.log 2>&1 &
echo $! > /tmp/desktop/cloudflared.pid

URL=""
for _ in $(seq 1 60); do
  URL="$(grep -oE 'https://[a-z0-9-]+\.trycloudflare\.com' /tmp/desktop/cloudflared.log | head -1)"
  [ -n "$URL" ] && break; sleep 1
done
[ -n "$URL" ] || { echo "Tunnel gagal (lihat /tmp/desktop/cloudflared.log)." >&2; exit 1; }

echo "=============================================================================="
echo "TUNNEL LOGIN AKTIF"
echo "  Buka di TAB BROWSER BIASA : ${URL}/vnc.html?autoconnect=true&resize=scale&reconnect=true&reconnect_delay=2000"
echo "  Password VNC             : ${PASS}"
echo "  Setelah login selesai    : bash /home/user/tools/bin/start-tunnel.sh stop"
echo "=============================================================================="
wait
