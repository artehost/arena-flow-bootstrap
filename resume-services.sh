#!/usr/bin/env bash
# Fast recovery script after Arena.ai sandbox resumes from snapshot / hibernation.
# Restores /usr/local/bin symlinks, compiled/ -> dist/, and reinstalls node_modules if snapshot excluded them.
set -euo pipefail

export PATH="/home/user/tools/bin:/usr/local/bin:$PATH"
export LD_LIBRARY_PATH="/home/user/tools/lib:/usr/local/lib:${LD_LIBRARY_PATH:-}"
export DISPLAY=":99"

if sudo -n true >/dev/null 2>&1; then
  for b in node npm npx corepack; do
    sudo ln -sf "/home/user/tools/node-v22.23.5-linux-x64/bin/${b}" "/usr/local/bin/${b}"
  done
  for s in whisper-cli whisper-vad-speech-segments flow-cli flow-tools-cli flow-cookie-import flow-cookie-export flow-scan-qr launch-login-chrome.sh; do
    [ -f "/home/user/tools/bin/${s}" ] && sudo ln -sf "/home/user/tools/bin/${s}" "/usr/local/bin/${s}"
  done
  if [ -d /home/user/tools/lib ]; then
    sudo cp -Pf /home/user/tools/lib/*.so* /usr/local/lib/ 2>/dev/null || true
    sudo ldconfig 2>/dev/null || true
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

echo "Resume check complete: Node $(node -v), flow-mcp + flow-tools-mcp ready."
