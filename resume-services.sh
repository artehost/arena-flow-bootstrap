#!/usr/bin/env bash
# Fast recovery script after Arena.ai sandbox resumes from snapshot / hibernation / REBOOT.  (kit v1.3)
# Restores exec bits, /usr/local/bin symlinks, swap, compiled/ -> dist/, and reinstalls node_modules if
# the snapshot excluded them. Layanan latar (desktop, Studio, Chrome) TETAP dinyalakan lewat start_process
# — lihat AGENT-BOOTSTRAP.md seksi A2/D.
set -euo pipefail

export PATH="/home/user/tools/bin:/usr/local/bin:$PATH"
export LD_LIBRARY_PATH="/home/user/tools/lib:/usr/local/lib:${LD_LIBRARY_PATH:-}"
export DISPLAY=":99"

# Bit eksekusi hilang setelah reboot (terbukti: "Permission denied" pada flow-cli)
chmod +x /home/user/tools/bin/* 2>/dev/null || true

# Node v22: snapshot memulihkan folder node TANPA bin/ & lib/ (lib/node_modules dikecualikan, binary
# ~120 MB melewati batas) -> symlink menggantung & mcp-config (tools/bin/node) rusak. Pulihkan dulu.
NODE_VER="v22.23.5"; NODE_DIR="/home/user/tools/node-${NODE_VER}-linux-x64"
if [ ! -x "${NODE_DIR}/bin/node" ]; then
  echo "Resume: binary Node ${NODE_VER} hilang dari snapshot -> unduh ulang..."
  rm -rf "${NODE_DIR}"
  if curl -fsSL "https://nodejs.org/dist/${NODE_VER}/node-${NODE_VER}-linux-x64.tar.xz" -o /tmp/node22.tar.xz \
     && tar -xJf /tmp/node22.tar.xz -C /home/user/tools; then
    rm -f /tmp/node22.tar.xz
  else
    echo "Resume: unduh Node gagal — memakai node sistem bila ada." >&2
  fi
fi
for b in node npm npx corepack; do
  if [ -x "${NODE_DIR}/bin/${b}" ]; then ln -sf "${NODE_DIR}/bin/${b}" "/home/user/tools/bin/${b}"
  elif [ -x "/usr/bin/${b}" ]; then ln -sf "/usr/bin/${b}" "/home/user/tools/bin/${b}"   # fallback, jangan menggantung
  fi
done
hash -r

# Paket apt (chromium, ffmpeg, openbox, …) TIDAK persist setelah reboot -> deteksi & beri tahu
MISSING=()
for c in ffmpeg Xvfb x11vnc websockify openbox xdotool; do command -v "$c" >/dev/null 2>&1 || MISSING+=("$c"); done
command -v google-chrome >/dev/null 2>&1 || command -v chromium >/dev/null 2>&1 || MISSING+=(chromium)
if [ "${#MISSING[@]}" -gt 0 ]; then
  echo "Resume: paket sistem hilang (${MISSING[*]}) -> jalankan ulang: bash /home/user/arena-flow-bootstrap/bootstrap.sh"
fi

if sudo -n true >/dev/null 2>&1; then
  for b in node npm npx corepack; do
    [ -e "/home/user/tools/bin/${b}" ] && sudo ln -sf "/home/user/tools/bin/${b}" "/usr/local/bin/${b}"
  done
  for s in whisper-cli whisper-vad-speech-segments flow-cli flow-tools-cli flow-cookie-import flow-cookie-export flow-scan-qr launch-login-chrome.sh start-desktop.sh start-tunnel.sh; do
    [ -f "/home/user/tools/bin/${s}" ] && sudo ln -sf "/home/user/tools/bin/${s}" "/usr/local/bin/${s}"
  done
  if [ -d /home/user/tools/lib ]; then
    sudo cp -Pf /home/user/tools/lib/*.so* /usr/local/lib/ 2>/dev/null || true
    sudo ldconfig 2>/dev/null || true
  fi
  # Swap hilang saat reboot (/swapfile di luar /home/user)
  if [ "$(awk 'NR>1' /proc/swaps | wc -l)" -eq 0 ]; then
    { [ -f /swapfile ] || { sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile >/dev/null; }; } \
      && sudo swapon /swapfile && echo "Resume: swap 2 GB aktif" || true
  fi
else
  echo "Resume: mode rootless — melewati symlink/copy sistem (wrapper di tools/bin sudah cukup)."
fi

if [ ! -d /home/user/flow-mcp/node_modules ]; then
  (cd /home/user/flow-mcp && npm install --onnxruntime-node-install-cuda=skip --no-audit --no-fund)
fi
if [ ! -f /home/user/flow-mcp/dist/index.js ] && [ -d /home/user/flow-mcp/compiled ]; then
  cp -r /home/user/flow-mcp/compiled /home/user/flow-mcp/dist
fi

if [ -d /home/user/flow-tools-mcp ]; then
  if [ ! -d /home/user/flow-tools-mcp/node_modules ]; then
    (cd /home/user/flow-tools-mcp && npm install --no-audit --no-fund)
  fi
  if [ ! -f /home/user/flow-tools-mcp/dist/index.js ] && [ -d /home/user/flow-tools-mcp/compiled ]; then
    cp -r /home/user/flow-tools-mcp/compiled /home/user/flow-tools-mcp/dist
  fi
fi

# Profil Chrome sering TIDAK ikut snapshot (ribuan file) -> login hilang di sesi baru
if [ ! -f /home/user/.flow-mcp/chrome-profile/Default/Cookies ]; then
  echo "Resume: profil Chrome kosong -> user perlu login ulang (noVNC 6080) atau kirim file cookies (flow-cookie-import --shred)."
fi

echo "Resume check complete: Node $(node -v 2>/dev/null || echo '?'), flow-mcp + flow-tools-mcp ready."
echo "Berikutnya (agent, via start_process): start-desktop.sh -> Flow Studio -> launch-login-chrome.sh"
