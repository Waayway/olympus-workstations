#!/usr/bin/env bash
# Bench the voice-front LLM on the 9070 XT (hephaestus, NixOS, Vulkan).
# Run on the PC itself:  bash bench-pc.sh
# Needs network for the first model download (~5 GB), ~10 GB disk.
set -euo pipefail

MODEL_DIR=${MODEL_DIR:-$HOME/.cache/voice-front-bench}
GGUF_URL=${GGUF_URL:-https://huggingface.co/unsloth/Qwen3-4B-Instruct-2507-GGUF/resolve/main/Qwen3-4B-Instruct-2507-Q4_K_M.gguf}
mkdir -p "$MODEL_DIR"
GGUF="$MODEL_DIR/qwen3-4b-instruct-q4_k_m.gguf"

if [ ! -f "$GGUF" ]; then
  echo "Downloading model (once)..."
  curl -L --fail -o "$GGUF" "$GGUF_URL"
fi

# llama.cpp with Vulkan support from nixpkgs.
exec nix shell nixpkgs#llama-cpp-vulkan -c llama-cli \
  -m "$GGUF" \
  -ngl 99 \
  --temp 0 \
  -p "You are a concise voice assistant. Answer in one short sentence.
User: The stage rig at the theater is making a buzzing noise when the dimmer ramps. What is the most likely cause?
Assistant:" \
  -n 128 \
  --no-display-prompt \
  2>&1 | tee "$MODEL_DIR/bench-pc.log"

echo
echo "Look for the last 'eval time' line: tokens/second is the number that matters."
echo "Pass marks: >= 25 tok/s means the front model can hold a conversation."
echo "Paste the whole output back to the agent (or to Iris) for the verdict."
