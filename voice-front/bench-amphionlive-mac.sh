#!/usr/bin/env bash
# AmphionLive-1.0 (full-duplex, interruptible mid-reply) on Apple Silicon via MLX.
# Mac only: the model server wants NVIDIA or Apple Silicon, and this path is the
# Apple Silicon one. 16 GB unified memory minimum.
#
# SIZE: 4B default (~5.5 GB peak, the 16 GB-Mac pick); 1.7B if memory is tight
# (~4.2 GB); 9B needs 24 GB+ (tested on a 24 GB M4, ~8.1 GB peak).
# Tools come from nix (nixpkgs#uv); the Python stack is a venv the project's own
# installer builds with that uv.
set -euo pipefail

SIZE=${SIZE:-4B}
case "$SIZE" in 1.7B|4B|9B) ;; *) echo "SIZE must be 1.7B, 4B or 9B"; exit 1 ;; esac

command -v nix >/dev/null 2>&1 || { echo "nix not found; install nix first"; exit 1; }

[ -d AmphionLive ] || git clone https://github.com/AmphionTeam/AmphionLive
cd AmphionLive

# install.sh uses whatever uv is on PATH; nix provides it.
nix shell nixpkgs#uv -c bash -c "SIZE=$SIZE bash mac/install.sh"
# shellcheck disable=SC1091
source mac/.venv/bin/activate

MODEL_DIR="${AMPHION_HOME:-$HOME/.cache/amphionlive-mlx}/mlx-v4.3-$(echo "$SIZE" | tr 'A-Z' 'a-z')"
# hf CLI from the venv if it has one, else via uvx.
if command -v hf >/dev/null 2>&1; then
  HF=hf
else
  HF=(nix shell nixpkgs#uv -c uvx --from huggingface_hub hf)
fi

if [ ! -d "$MODEL_DIR" ]; then
  "${HF[@]}" download "AmphionLive/AmphionLive-1.0-$SIZE-MLX-4bit" --local-dir "$MODEL_DIR"
fi
"${HF[@]}" download mlx-community/Kokoro-82M-bf16 || true

echo
echo "Bundle in $MODEL_DIR. Start the server, then the browser client"
echo "(mac/README.md, 'Run Locally'):"
echo
echo "  PYTHONPATH=mac python -m amphionlive_mlx.server \\"
echo "    --model-dir $MODEL_DIR --pair-listening --host 127.0.0.1 --port 8080"
echo
echo "Note: the bundled offline Talker wants an M Max/Ultra for live calls;"
echo "on other chips keep the default mlx-audio voice (downloads on first use)."
echo "Pass: interrupt it mid-sentence and it stops and listens; report feel."
