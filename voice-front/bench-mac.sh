#!/usr/bin/env bash
# Bench the voice-front LLM on Apple Silicon via MLX.
# Run on the Mac itself:  bash bench-mac.sh
# Tools come from nix (nixpkgs#uv); mlx-lm itself is a PyPI wheel uvx fetches.
set -euo pipefail

command -v nix >/dev/null 2>&1 || { echo "nix not found; install nix first"; exit 1; }

# 4-bit Qwen3-4B is the same model the PC bench uses; ~2.5 GB download.
exec nix shell nixpkgs#uv -c uvx --from mlx-lm mlx_lm.generate \
  --model mlx-community/Qwen3-4B-Instruct-2507-4bit \
  --temp 0 \
  --max-tokens 128 \
  --prompt "You are a concise voice assistant. Answer in one short sentence.
User: The stage rig at the theater is making a buzzing noise when the dimmer ramps. What is the most likely cause?
Assistant:" \
  2>&1 | tee bench-mac.log

echo
echo "The last line reports tokens per second. Pass mark: >= 25 tok/s."
echo "Paste the output back to the agent for the verdict."
