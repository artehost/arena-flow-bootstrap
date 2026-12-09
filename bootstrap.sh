#!/usr/bin/env bash
# ==============================================================================
# Arena.ai End-to-End Bootstrap — Google Flow Full Ecosystem (kit v1.3)
# Installs & configures:
#   - Node.js v22.23.5 LTS (global PATH)
#   - FFmpeg, FFprobe, Google Chrome, Xvfb, x11vnc, noVNC/websockify, zbar-tools
#   - Prebuilt Whisper.cpp (whisper-cli + whisper-vad-speech-segments + libs)
#   - GTAI-1/flow-mcp (upstream clone + Arena sandbox auto-patch + Kokoro CPU)
#   - Sidecar flow-tools-mcp (9 Tools tab tools + 34 Template Schema + Recipes)
#   - Skills (SKILL.md) + CLI bridges (flow-cli, flow-tools-cli, flow-cookie-import, flow-scan-qr)
# ==============================================================================
set -euo pipefail

# Mode ROOTLESS: bila sudo tidak tersedia (minta password / tidak ada), semua
# paket sistem diunduh tanpa root (apt-get download + dpkg -x) ke sysroot.
ROOTLESS=0
if [ "${FORCE_ROOTLESS:-0}" = "1" ]; then ROOTLESS=1
elif ! sudo -n true >/dev/null 2>&1; then ROOTLESS=1; fi

# Komponen opsional (jalur AI-Video + Remotion): --with-remotion | --with-whisperx | --with-pipeline
WITH_REMOTION=0; WITH_WHISPERX=0; WITH_PIPELINE=0
for _arg in "$@"; do
  case "$_arg" in
    --with-remotion) WITH_REMOTION=1 ;;
    --with-whisperx) WITH_WHISPERX=1 ;;
    --with-pipeline) WITH_PIPELINE=1 ;;
    *) echo "Flag tidak dikenal: $_arg (pakai: --with-remotion | --with-whisperx | --with-pipeline)" >&2; exit 1 ;;
  esac
done

KIT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
SYSROOT="/home/user/tools/sysroot"
APT_LISTS="/home/user/.apt/lists"
NODE_VER="v22.23.5"
NODE_DIR="/home/user/tools/node-${NODE_VER}-linux-x64"

rootless_install() {
  # $@ = daftar paket top-level; unduh + ekstrak rekursif ke sysroot (idempoten per paket)
  local need=() p
  for p in "$@"; do [ -f "${SYSROOT}/.have-${p}" ] || need+=("$p"); done
  [ "${#need[@]}" -eq 0 ] && return 0
  echo "  [rootless] mengunduh ${need[*]} (+dependensi) tanpa sudo..."
  mkdir -p "${APT_LISTS}/partial" "${SYSROOT}/.deb"
  apt-get -o Dir::State::Lists="${APT_LISTS}" update -qq 2>/dev/null || true
  local deps
  deps="$(apt-cache -o Dir::State::Lists="${APT_LISTS}" depends --recurse --no-recommends --no-suggests --no-conflicts --no-breaks --no-replaces --no-enhances "${need[@]}" 2>/dev/null | grep -E '^[a-z0-9][a-z0-9.+-]*$' | sort -u || true)"
  [ -n "${deps}" ] || deps="${need[*]}"
  ( cd "${SYSROOT}/.deb" && apt-get -o Dir::State::Lists="${APT_LISTS}" download ${deps} >/dev/null 2>&1 )
  local debs=( "${SYSROOT}/.deb"/*.deb )
  [ "${#debs[@]}" -gt 0 ] || { echo "  [rootless] GAGAL: tidak ada .deb terunduh" >&2; return 1; }
  local f
  for f in "${debs[@]}"; do dpkg -x "$f" "${SYSROOT}"; done
  rm -f "${debs[@]}"
  for p in "${need[@]}"; do touch "${SYSROOT}/.have-${p}"; done
}

rootless_wrapper() {
  # $1=nama wrapper  $2=path relatif di sysroot  $3=argumen tambahan (opsional)
  local name="$1" rel="$2" extra="${3:-}"
  command -v "$name" >/dev/null 2>&1 && return 0
  [ -x "/home/user/tools/bin/${name}" ] && return 0
  if [ ! -e "${SYSROOT}/${rel}" ]; then
    # fallback lokasi bin chromium di Debian
    if [ -e "${SYSROOT}/usr/lib/chromium/chromium" ]; then rel="usr/lib/chromium/chromium"
    else echo "  [rootless] ${rel} tidak ada di sysroot — lewati ${name}" >&2; return 1; fi
  fi
  cat > "/home/user/tools/bin/${name}" <<WREOF
#!/usr/bin/env bash
export LD_LIBRARY_PATH="${SYSROOT}/usr/lib/x86_64-linux-gnu:${SYSROOT}/usr/lib:${SYSROOT}/lib/x86_64-linux-gnu:${SYSROOT}/usr/lib64:${SYSROOT}/usr/lib/x86_64-linux-gnu/dri:${SYSROOT}/usr/lib/x86_64-linux-gnu/pulseaudio:\${LD_LIBRARY_PATH:-}"
export PYTHONPATH="${SYSROOT}/usr/lib/python3/dist-packages:\${PYTHONPATH:-}"
export XKB_CONFIG_ROOT="\${XKB_CONFIG_ROOT:-${SYSROOT}/usr/share/X11/xkb}"
[ -f "${SYSROOT}/etc/fonts-local.conf" ] && export FONTCONFIG_FILE="\${FONTCONFIG_FILE:-${SYSROOT}/etc/fonts-local.conf}"
exec "${SYSROOT}/${rel}" "\$@" ${extra}
WREOF
  chmod +x "/home/user/tools/bin/${name}"
}

rootless_fonts_conf() {
  [ -d "${SYSROOT}/usr/share/fonts" ] || return 0
  cat > "${SYSROOT}/etc/fonts-local.conf" <<'FEOF'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <dir>/home/user/tools/sysroot/usr/share/fonts</dir>
  <dir>/usr/share/fonts</dir>
  <cachedir>/home/user/.cache/fontconfig</cachedir>
  <include ignore_missing="yes">/home/user/tools/sysroot/etc/fonts/conf.d</include>
</fontconfig>
FEOF
}

mkdir -p /home/user/tools/bin /home/user/tools/lib /home/user/flow-mcp-out /home/user/skills /home/user/.flow-mcp/tool-recipes
export PATH="/home/user/tools/bin:/usr/local/bin:$PATH"

echo "[1/9] Memeriksa paket sistem (FFmpeg, Xvfb, x11vnc, noVNC, zbar, unzip)..."
if [ "$ROOTLESS" = "1" ]; then
  echo "      Mode ROOTLESS (tanpa sudo) -> sysroot ${SYSROOT}"
  R_PKGS=()
  command -v ffmpeg >/dev/null 2>&1 || R_PKGS+=(ffmpeg)
  command -v Xvfb >/dev/null 2>&1 || R_PKGS+=(xvfb)
  command -v x11vnc >/dev/null 2>&1 || R_PKGS+=(x11vnc)
  command -v websockify >/dev/null 2>&1 || R_PKGS+=(websockify)
  command -v zbarimg >/dev/null 2>&1 || R_PKGS+=(zbar-tools)
  command -v unzip >/dev/null 2>&1 || R_PKGS+=(unzip)
  command -v openbox >/dev/null 2>&1 || R_PKGS+=(openbox)
  command -v xdotool >/dev/null 2>&1 || R_PKGS+=(xdotool)
  [ -f /usr/share/novnc/vnc.html ] || R_PKGS+=(novnc)
  [ -d /usr/share/fonts ] || R_PKGS+=(fontconfig fonts-dejavu-core fonts-liberation)
  if [ "${#R_PKGS[@]}" -gt 0 ]; then rootless_install "${R_PKGS[@]}"; fi
  rootless_wrapper ffmpeg usr/bin/ffmpeg
  rootless_wrapper ffprobe usr/bin/ffprobe
  rootless_wrapper Xvfb usr/bin/Xvfb
  rootless_wrapper x11vnc usr/bin/x11vnc
  rootless_wrapper websockify usr/bin/websockify
  rootless_wrapper zbarimg usr/bin/zbarimg
  rootless_wrapper unzip usr/bin/unzip
  rootless_wrapper openbox usr/bin/openbox || true
  rootless_wrapper xdotool usr/bin/xdotool || true
  rootless_fonts_conf
else
  NEED_APT=()
  command -v ffmpeg >/dev/null 2>&1     || NEED_APT+=(ffmpeg)
  command -v Xvfb >/dev/null 2>&1       || NEED_APT+=(xvfb)
  command -v x11vnc >/dev/null 2>&1     || NEED_APT+=(x11vnc)
  command -v websockify >/dev/null 2>&1 || NEED_APT+=(websockify)
  [ -f /usr/share/novnc/vnc.html ]      || NEED_APT+=(novnc)
  command -v openbox >/dev/null 2>&1    || NEED_APT+=(openbox)
  command -v xdotool >/dev/null 2>&1    || NEED_APT+=(xdotool)
  command -v zbarimg >/dev/null 2>&1    || NEED_APT+=(zbar-tools)
  command -v unzip >/dev/null 2>&1      || NEED_APT+=(unzip)
  if [ "${#NEED_APT[@]}" -gt 0 ]; then
    sudo apt-get update -qq
    sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends "${NEED_APT[@]}"
  fi
fi

# Swap 2 GB (hanya mode sudo): RAM 2 GB tanpa swap -> tab Chrome "Target crashed" / render OOM-killed.
# /swapfile ada di luar /home/user -> hilang saat reboot; resume-services.sh mengaktifkannya lagi.
if [ "$ROOTLESS" = "0" ] && [ "$(awk 'NR>1' /proc/swaps | wc -l)" -eq 0 ]; then
  { [ -f /swapfile ] || { sudo fallocate -l 2G /swapfile && sudo chmod 600 /swapfile && sudo mkswap /swapfile >/dev/null; }; } \
    && sudo swapon /swapfile && echo "      Swap 2 GB aktif" || echo "      (swap gagal dibuat — lanjut tanpa swap)"
fi

echo "[2/9] Memasang & mengaktifkan Node.js ${NODE_VER}..."
if [ ! -x "${NODE_DIR}/bin/node" ]; then
  curl -fsSL "https://nodejs.org/dist/${NODE_VER}/node-${NODE_VER}-linux-x64.tar.xz" -o /tmp/node22.tar.xz
  tar -xJf /tmp/node22.tar.xz -C /home/user/tools
  rm -f /tmp/node22.tar.xz
fi
for b in node npm npx corepack; do
  ln -sf "${NODE_DIR}/bin/${b}" "/home/user/tools/bin/${b}"
  [ "$ROOTLESS" = "1" ] || sudo ln -sf "${NODE_DIR}/bin/${b}" "/usr/local/bin/${b}"
done
export PATH="/home/user/tools/bin:/usr/local/bin:$PATH"

echo "[3/9] Memeriksa Chrome/Chromium..."
if ! command -v google-chrome >/dev/null 2>&1 && ! command -v chromium >/dev/null 2>&1; then
  if [ "$ROOTLESS" = "1" ]; then
    echo "      [rootless] mengunduh chromium (+dependensi, bisa ~1-2 GB)..."
    rootless_install chromium
    rootless_wrapper chromium usr/lib/chromium/chromium --no-sandbox
    rootless_fonts_conf
  else
    sudo apt-get update -qq
    # chromium dulu: deb Google sering OOM saat ekstrak liboptimization_guide di RAM 2 GB
    if ! sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends chromium; then
      curl -fsSL https://dl.google.com/linux/direct/google-chrome-stable_current_amd64.deb -o /tmp/chrome.deb
      sudo DEBIAN_FRONTEND=noninteractive apt-get install -y /tmp/chrome.deb
      rm -f /tmp/chrome.deb
    fi
  fi
fi

CHROME_BIN="$(command -v google-chrome || command -v chromium || command -v chromium-browser || true)"
# wrapper rootless dipakai apa adanya (menyuntik LD_LIBRARY_PATH + --no-sandbox)
[ -x /home/user/tools/bin/chromium ] && CHROME_BIN="/home/user/tools/bin/chromium"
echo "      FLOW_MCP_CHROME=${CHROME_BIN:-<tidak ditemukan>}"
mkdir -p /home/user/.flow-mcp && printf "%s" "${CHROME_BIN}" > /home/user/.flow-mcp/chrome-path

echo "[4/9] Memasang Whisper (prebuilt Linux x64 instan)..."
if [ -f "${KIT_DIR}/prebuilt/linux-x64/bin/whisper-cli.bin" ] && [ "$(uname -m)" = "x86_64" ]; then
  cp -f "${KIT_DIR}/prebuilt/linux-x64/bin/whisper-cli.bin" /home/user/tools/bin/whisper-cli.bin
  cp -f "${KIT_DIR}/prebuilt/linux-x64/bin/whisper-vad-speech-segments.bin" /home/user/tools/bin/whisper-vad-speech-segments.bin
  chmod +x /home/user/tools/bin/whisper-cli.bin /home/user/tools/bin/whisper-vad-speech-segments.bin

  cp -f "${KIT_DIR}/prebuilt/linux-x64/lib/"*.so* /home/user/tools/lib/
  ln -sf libwhisper.so.1.9.6 /home/user/tools/lib/libwhisper.so.1
  ln -sf libwhisper.so.1 /home/user/tools/lib/libwhisper.so
  ln -sf libggml.so.1.1.0 /home/user/tools/lib/libggml.so.1
  ln -sf libggml.so.1 /home/user/tools/lib/libggml.so
  ln -sf libggml-base.so.1.1.0 /home/user/tools/lib/libggml-base.so.1
  ln -sf libggml-base.so.1 /home/user/tools/lib/libggml-base.so
  ln -sf libggml-cpu.so.1.1.0 /home/user/tools/lib/libggml-cpu.so.1
  ln -sf libggml-cpu.so.1 /home/user/tools/lib/libggml-cpu.so

  if [ "$ROOTLESS" = "0" ]; then
    sudo cp -Pf /home/user/tools/lib/*.so* /usr/local/lib/
    echo "/home/user/tools/lib" | sudo tee /etc/ld.so.conf.d/whisper-tools.conf >/dev/null
    sudo ldconfig
  fi
else
  [ "$ROOTLESS" = "1" ] && { echo "Prebuilt tidak cocok & mode rootless — tidak bisa kompilasi. Hentikan." >&2; exit 1; }
  echo "Prebuilt tidak cocok untuk arsitektur ini; mengompilasi whisper.cpp dari source..."
  sudo DEBIAN_FRONTEND=noninteractive apt-get install -y --no-install-recommends cmake build-essential
  git clone --depth 1 https://github.com/ggml-org/whisper.cpp.git /tmp/whisper.cpp
  cmake -S /tmp/whisper.cpp -B /tmp/whisper.cpp/build -DCMAKE_BUILD_TYPE=Release
  cmake --build /tmp/whisper.cpp/build -j"$(nproc)" --target whisper-cli whisper-vad-speech-segments
  cp -Lf /tmp/whisper.cpp/build/bin/whisper-cli /home/user/tools/bin/whisper-cli.bin
  cp -Lf /tmp/whisper.cpp/build/bin/whisper-vad-speech-segments /home/user/tools/bin/whisper-vad-speech-segments.bin
  find /tmp/whisper.cpp/build -name "*.so*" -exec cp -Pf {} /home/user/tools/lib/ \;
  sudo cp -Pf /home/user/tools/lib/*.so* /usr/local/lib/
  sudo ldconfig
  rm -rf /tmp/whisper.cpp
fi

cat > /home/user/tools/bin/whisper-cli <<'EOF'
#!/usr/bin/env bash
export LD_LIBRARY_PATH="/home/user/tools/lib:/usr/local/lib:${LD_LIBRARY_PATH:-}"
exec /home/user/tools/bin/whisper-cli.bin "$@"
EOF
cat > /home/user/tools/bin/whisper-vad-speech-segments <<'EOF'
#!/usr/bin/env bash
export LD_LIBRARY_PATH="/home/user/tools/lib:/usr/local/lib:${LD_LIBRARY_PATH:-}"
exec /home/user/tools/bin/whisper-vad-speech-segments.bin "$@"
EOF
chmod +x /home/user/tools/bin/whisper-cli /home/user/tools/bin/whisper-vad-speech-segments
if [ "$ROOTLESS" = "0" ]; then
  sudo ln -sf /home/user/tools/bin/whisper-cli /usr/local/bin/whisper-cli
  sudo ln -sf /home/user/tools/bin/whisper-vad-speech-segments /usr/local/bin/whisper-vad-speech-segments
fi

echo "[5/9] Menyiapkan GTAI-1/flow-mcp + Auto-Patch Arena Sandbox..."
if [ ! -d /home/user/flow-mcp/.git ]; then
  rm -rf /home/user/flow-mcp
  git clone --depth 1 https://github.com/GTAI-1/flow-mcp.git /home/user/flow-mcp
else
  git -C /home/user/flow-mcp checkout -- src/ 2>/dev/null || true
  git -C /home/user/flow-mcp pull --ff-only || true
fi
node "${KIT_DIR}/scripts/patch-flow-mcp.mjs" /home/user/flow-mcp
if [ ! -d /home/user/flow-mcp/node_modules ]; then
  (cd /home/user/flow-mcp && npm install --onnxruntime-node-install-cuda=skip --no-audit --no-fund)
fi
(cd /home/user/flow-mcp && npm run build)
rm -rf /home/user/flow-mcp/compiled && cp -r /home/user/flow-mcp/dist /home/user/flow-mcp/compiled

echo "[6/9] Menyiapkan Sidecar flow-tools-mcp..."
mkdir -p /home/user/flow-tools-mcp
cp -r "${KIT_DIR}/flow-tools-mcp/"* /home/user/flow-tools-mcp/
if [ ! -d /home/user/flow-tools-mcp/node_modules ]; then
  (cd /home/user/flow-tools-mcp && npm install --no-audit --no-fund)
fi
(cd /home/user/flow-tools-mcp && npm run build)
rm -rf /home/user/flow-tools-mcp/compiled && cp -r /home/user/flow-tools-mcp/dist /home/user/flow-tools-mcp/compiled

echo "[7/9] Memasang CLI Bridges, noVNC Web UI, Skills, Recipes & MCP Config..."
for s in flow-cli flow-tools-cli flow-cookie-import flow-cookie-export flow-scan-qr launch-login-chrome.sh start-desktop.sh start-tunnel.sh; do
  cp -f "${KIT_DIR}/scripts/${s}" "/home/user/tools/bin/${s}"
  chmod +x "/home/user/tools/bin/${s}"
  [ "$ROOTLESS" = "1" ] || sudo ln -sf "/home/user/tools/bin/${s}" "/usr/local/bin/${s}"
done
cp -f "${KIT_DIR}/resume-services.sh" /home/user/flow-mcp/start-services.sh
chmod +x /home/user/flow-mcp/start-services.sh

rm -rf /home/user/tools/novnc
if [ -d /usr/share/novnc ]; then
  cp -rL /usr/share/novnc /home/user/tools/novnc
else
  cp -rL "${SYSROOT}/usr/share/novnc" /home/user/tools/novnc
fi
cp -f "${KIT_DIR}/config/novnc-index.html" /home/user/tools/novnc/index.html
sed "s#__FLOW_MCP_CHROME__#${CHROME_BIN}#g" "${KIT_DIR}/config/mcp-config.json" > /home/user/flow-mcp/mcp-config.json

cp -r "${KIT_DIR}/skills/"* /home/user/skills/
mkdir -p /home/user/.claude/skills/google-flow
cp -f "${KIT_DIR}/skills/google-flow-full-ecosystem/SKILL.md" /home/user/.claude/skills/google-flow/SKILL.md

if compgen -G "${KIT_DIR}/recipes/*.json" > /dev/null; then
  cp -f "${KIT_DIR}/recipes/"*.json /home/user/.flow-mcp/tool-recipes/
fi

if [ -n "${GEMINI_API_KEY:-}" ]; then
  printf "%s" "$GEMINI_API_KEY" > /home/user/.flow-mcp/gemini-key
  chmod 600 /home/user/.flow-mcp/gemini-key
fi

echo "[8/9] Menyimpan variabel lingkungan ke ~/.bashrc & ~/.profile..."
for rc in /home/user/.bashrc /home/user/.profile; do
  touch "$rc"
  # buang blok v1.0–v1.2 (tanpa penanda akhir) & blok bertanda lama, lalu tulis ulang — env selalu terbaru
  sed -i '/^# Arena Google Flow Ecosystem$/,/^export FLOW_MCP_OUTPUT=.*$/d; /^# >>> arena-flow >>>$/,/^# <<< arena-flow <<<$/d' "$rc"
  {
    echo '# >>> arena-flow >>>'
    echo 'export PATH="/home/user/tools/bin:/usr/local/bin:$PATH"'
    echo 'export LD_LIBRARY_PATH="/home/user/tools/lib:/usr/local/lib:${LD_LIBRARY_PATH:-}"'
    echo 'export DISPLAY="${DISPLAY:-:99}"'
    echo 'export FLOW_MCP_OUTPUT="/home/user/flow-mcp-out"'
    echo "export FLOW_MCP_CHROME=\"${CHROME_BIN}\""
    echo '# <<< arena-flow <<<'
  } >> "$rc"
done

echo "[9/9] Komponen opsional pipeline AI-Video (Remotion + WhisperX)..."
if [ "$WITH_REMOTION" = "1" ] || [ "$WITH_PIPELINE" = "1" ]; then
  REMOTION_DIR="/home/user/remotion"
  # migrasi scaffold v1.0–v1.2 yang rusak (mengimpor `Text`, yang tidak diekspor paket remotion)
  if [ -f "${REMOTION_DIR}/src/Main.js" ] && grep -q "AbsoluteFill, Text" "${REMOTION_DIR}/src/Main.js"; then
    rm -f "${REMOTION_DIR}/src/index.js" "${REMOTION_DIR}/src/Root.js" "${REMOTION_DIR}/src/Main.js" "${REMOTION_DIR}/package.json"
  fi
  if [ ! -f "${REMOTION_DIR}/package.json" ]; then
    mkdir -p "${REMOTION_DIR}/src" "${REMOTION_DIR}/public"
    cat > "${REMOTION_DIR}/package.json" <<'EOF'
{
  "name": "arena-remotion",
  "version": "1.0.0",
  "private": true,
  "scripts": { "studio": "remotion studio", "render": "remotion render" },
  "dependencies": {
    "@remotion/cli": "^4.0.0",
    "react": "^18.3.1",
    "react-dom": "^18.3.1",
    "remotion": "^4.0.0"
  }
}
EOF
    cat > "${REMOTION_DIR}/src/index.jsx" <<'EOF'
import { registerRoot } from "remotion";
import { RemotionRoot } from "./Root";
registerRoot(RemotionRoot);
EOF
    cat > "${REMOTION_DIR}/src/Root.jsx" <<'EOF'
import React from "react";
import { Composition } from "remotion";
import { Main } from "./Main";
export const RemotionRoot = () => (
  <Composition id="Main" component={Main} durationInFrames={600} fps={30} width={1920} height={1080} />
);
EOF
    cat > "${REMOTION_DIR}/src/Main.jsx" <<'EOF'
import React from "react";
import { AbsoluteFill } from "remotion";
export const Main = () => (
  <AbsoluteFill style={{ backgroundColor: "#111111", justifyContent: "center", alignItems: "center" }}>
    <div style={{ color: "#EFECE1", fontFamily: "sans-serif", fontSize: 96, fontWeight: 800 }}>
      REMOTION OK
    </div>
  </AbsoluteFill>
);
EOF
  fi
  if [ ! -d "${REMOTION_DIR}/node_modules" ]; then
    (cd "${REMOTION_DIR}" && npm install --no-audit --no-fund)
  fi
  echo "  Remotion : $(cd "${REMOTION_DIR}" && npx remotion versions 2>/dev/null | head -n1)"
else
  echo "  Remotion : DILEWATI (tanpa --with-remotion / --with-pipeline)"
fi

if [ "$WITH_WHISPERX" = "1" ] || [ "$WITH_PIPELINE" = "1" ]; then
  WX_VENV="/home/user/tools/whisperx-venv"
  if [ ! -x "${WX_VENV}/bin/whisperx" ]; then
    # TMPDIR ke disk besar: /tmp (tmpfs ~1 GB) penuh saat ekstrak wheel torch (Errno 28)
    mkdir -p /home/user/.pip-tmp
    export TMPDIR="/home/user/.pip-tmp"
    python3 -m venv "${WX_VENV}"
    "${WX_VENV}/bin/pip" install -q -U pip
    "${WX_VENV}/bin/pip" install -q --no-cache-dir torch torchaudio --index-url https://download.pytorch.org/whl/cpu
    "${WX_VENV}/bin/pip" install -q --no-cache-dir whisperx
    unset TMPDIR
  fi
  ln -sf "${WX_VENV}/bin/whisperx" /home/user/tools/bin/whisperx
  if [ "$ROOTLESS" = "0" ]; then sudo ln -sf "${WX_VENV}/bin/whisperx" /usr/local/bin/whisperx 2>/dev/null || true; fi
  if whisperx --help >/dev/null 2>&1; then echo "  WhisperX : OK"; else echo "  WhisperX : terpasang (verifikasi --help gagal, cek manual)"; fi
else
  echo "  WhisperX : DILEWATI (tanpa --with-whisperx / --with-pipeline)"
fi

echo "=============================================================================="
echo "BOOTSTRAP SELESAI! kit v1.3 (mode: $([ "$ROOTLESS" = "1" ] && echo ROOTLESS || echo sudo))"
echo "LANGKAH BERIKUT (agent): start_process -> bash /home/user/tools/bin/start-desktop.sh  (AGENT-BOOTSTRAP.md A2)"
echo "  Node      : $(node -v)"
echo "  FFmpeg    : $(ffmpeg -version | head -n1 | awk '{print $3}')"
echo "  Chrome    : $(google-chrome --version 2>/dev/null || chromium --version 2>/dev/null || echo 'chromium (via AGENT-BOOTSTRAP)')"
echo "  Whisper   : $(whisper-cli --help 2>&1 | grep -m1 'usage:')"
echo "  Tools CLI : flow-cli (22 tools) + flow-tools-cli (9 tools)"
echo "  Desktop   : start-desktop.sh (Xvfb :99 + openbox + x11vnc + websockify heartbeat) · cadangan: start-tunnel.sh"
echo "  Swap      : $(awk 'NR>1{s+=$3}END{print (s?int(s/1024)" MB":"tidak ada")}' /proc/swaps)"
echo "  Remotion  : $([ -d /home/user/remotion/node_modules ] && echo terpasang || echo 'opsional (--with-remotion)')"
echo "  WhisperX  : $([ -x /home/user/tools/bin/whisperx ] && echo terpasang || echo 'opsional (--with-whisperx)')"
echo "=============================================================================="
