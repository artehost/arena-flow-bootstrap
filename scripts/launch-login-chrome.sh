#!/usr/bin/env bash
# Launch untouched Chrome/Chromium on DISPLAY=:99 (without Playwright CDP attachment during login)
# so Google Sign-In never flags automation sessions.  (kit v1.3)
set -euo pipefail
export PATH="/home/user/tools/bin:/usr/local/bin:$PATH"

export DISPLAY="${DISPLAY:-:99}"
PROFILE_DIR="${FLOW_MCP_HOME:-/home/user/.flow-mcp}/chrome-profile"
CDP_PORT="${FLOW_MCP_CDP_PORT:-9333}"
# Urutan: FLOW_MCP_CHROME -> chrome-path tulisan bootstrap -> google-chrome -> chromium
CHROME_BIN="${FLOW_MCP_CHROME:-}"
[ -z "$CHROME_BIN" ] && [ -s /home/user/.flow-mcp/chrome-path ] && CHROME_BIN="$(cat /home/user/.flow-mcp/chrome-path)"
[ -z "$CHROME_BIN" ] && CHROME_BIN="$(command -v google-chrome || command -v chromium || true)"
if [ -z "$CHROME_BIN" ] || [ ! -x "$CHROME_BIN" ]; then
  echo "google-chrome/chromium tidak ditemukan — jalankan bootstrap.sh dulu." >&2
  exit 1
fi
export FLOW_MCP_CHROME="$CHROME_BIN"
mkdir -p "$PROFILE_DIR"

if curl -fsS "http://127.0.0.1:${CDP_PORT}/json/version" >/dev/null 2>&1; then
  echo "Chrome Flow sudah berjalan di port CDP ${CDP_PORT}."
  exit 0
fi

# Display :99 harus hidup dulu (start-desktop.sh via start_process)
if [ ! -S "/tmp/.X11-unix/X${DISPLAY#:}" ]; then
  echo "Display ${DISPLAY} belum ada — jalankan start-desktop.sh lewat start_process dulu." >&2
  exit 1
fi

# Lock profil basi (sisa reboot/crash) memicu dialog MODAL "profile appears to be in use" yang
# menelan klik/ketik user di noVNC. Aman dihapus karena CDP mati = tidak ada Chrome yang memakai profil ini.
if ! pgrep -f -- "--user-data-dir=${PROFILE_DIR}" >/dev/null 2>&1; then
  rm -f "${PROFILE_DIR}/SingletonLock" "${PROFILE_DIR}/SingletonSocket" "${PROFILE_DIR}/SingletonCookie"
fi

# Jika profil sudah pernah login (ada Cookies), langsung buka Flow; jika baru, buka halaman Sign-In resmi menuju Flow.
if [ -f "${PROFILE_DIR}/Default/Cookies" ]; then
  START_URL="https://flow.google.com/?hl=en"
else
  START_URL="https://accounts.google.com/ServiceLogin?passive=1209600&osid=1&continue=https%3A%2F%2Fflow.google.com%2F%3Fhl%3Den&followup=https%3A%2F%2Fflow.google.com%2F%3Fhl%3Den&hl=en"
fi

setsid "$CHROME_BIN" \
  "--user-data-dir=${PROFILE_DIR}" \
  "--remote-debugging-port=${CDP_PORT}" \
  --no-first-run \
  --no-default-browser-check \
  --password-store=basic \
  --hide-crash-restore-bubble \
  --disable-session-crashed-bubble \
  --disable-dev-shm-usage \
  --disable-gpu \
  --window-position=0,0 \
  --window-size=1920,1080 \
  --start-maximized \
  "$START_URL" \
  </dev/null >/tmp/flow-chrome.log 2>&1 &

for _ in $(seq 1 40); do
  if curl -fsS "http://127.0.0.1:${CDP_PORT}/json/version" >/dev/null 2>&1; then
    echo "Chrome Flow aktif di DISPLAY=${DISPLAY} via ${CHROME_BIN} (CDP 127.0.0.1:${CDP_PORT}) -> ${START_URL}"
    exit 0
  fi
  sleep 0.5
done

echo "Gagal menghubungi port CDP ${CDP_PORT} (lihat /tmp/flow-chrome.log)." >&2
exit 1
