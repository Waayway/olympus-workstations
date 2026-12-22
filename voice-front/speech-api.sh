#!/usr/bin/env bash
# Run the OpenAI-compatible audio shim (speech_api.py) over the bench stack.
# Bind it where only the tailnet can reach it; the firewall does the rest.
#   speech-api.sh            # 0.0.0.0:8790
#   HOST=127.0.0.1 PORT=8790 speech-api.sh
set -euo pipefail

CACHE=${MODEL_DIR:-$HOME/.cache/voice-front-bench}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="${SPEECH_API_DIR:-$SCRIPT_DIR}"
HOST=${HOST:-0.0.0.0}
PORT=${PORT:-8790}
VENV="$CACHE/s2s-venv"

command -v nix >/dev/null 2>&1 || { echo "nix not found; install nix first"; exit 1; }
if [ ! -x "$VENV/bin/uvicorn" ]; then
  nix shell nixpkgs#python312 nixpkgs#uv -c bash -c "
    [ -d '$VENV' ] || uv venv '$VENV' --python python3
    uv pip install --python '$VENV/bin/python' 'fastapi==0.115.6' 'uvicorn[standard]==0.34.0'
  "
fi

# NixOS has no system libstdc++; the wheels need the nix one on LD_LIBRARY_PATH.
if [ "$(uname -s)" = Linux ]; then
  CC_LIB=$(nix build --no-link --print-out-paths nixpkgs#stdenv.cc.cc.lib)
  ZLIB_LIB=$(nix build --no-link --print-out-paths nixpkgs#zlib)
  export LD_LIBRARY_PATH="$CC_LIB/lib:$ZLIB_LIB/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi

# mp3/opus replies are encoded with ffmpeg: take it from PATH (the service puts
# it there), else from nixpkgs. Without it the shim would answer wav.
if command -v ffmpeg >/dev/null 2>&1; then
  exec "$VENV/bin/uvicorn" speech_api:app --app-dir "$APP_DIR" --host "$HOST" --port "$PORT"
fi
exec nix shell nixpkgs#ffmpeg -c "$VENV/bin/uvicorn" speech_api:app --app-dir "$APP_DIR" --host "$HOST" --port "$PORT"
