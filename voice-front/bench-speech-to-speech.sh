#!/usr/bin/env bash
# Bench huggingface/speech-to-speech: Silero VAD -> Parakeet STT -> LLM -> Qwen3-TTS,
# speaking the OpenAI Realtime protocol. Interactive: talk to it, Ctrl+C to stop,
# then report first-word latency and feel (the pass mark is feel + no stalls).
#
# Mac: all-MLX defaults (Qwen3.5-4B 4-bit, ~16 GB unified memory).
# PC (AMD, no NVIDIA): the LLM runs as a llama-server Vulkan process (same GGUF as
#   bench-pc.sh, so run that first if the model is not cached) and speech-to-speech
#   connects through its Responses API; STT and TTS run on CPU wheels.
# Tools come from nix (python312 + uv); the Python stack is a venv in the cache dir.
set -euo pipefail

CACHE=${MODEL_DIR:-$HOME/.cache/voice-front-bench}
SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
GGUF="$CACHE/qwen3-4b-instruct-q4_k_m.gguf"
VENV="$CACHE/s2s-venv"
mkdir -p "$CACHE"

# Qwen3-TTS wheel: CPU by default; ROCM=1 puts it on the GPU (needs ROCm
# userland on the host; if the wheel fails to load, rerun without ROCM).
if [ "${ROCM:-0}" = 1 ]; then
  QW_URL='https://huggingface.co/datasets/andito/qwentts-cpp-python-wheels/resolve/main/whl/rocm724/qwentts_cpp_python-0.5.0%2Brocm724-py3-none-linux_x86_64.whl'
else
  QW_URL='https://huggingface.co/datasets/andito/qwentts-cpp-python-wheels/resolve/main/whl/cpu/qwentts_cpp_python-0.5.0%2Bcpu-py3-none-manylinux_2_35_x86_64.whl'
fi

command -v nix >/dev/null 2>&1 || { echo "nix not found; install nix first"; exit 1; }

# `local` needs an audio backend in this session (PipeWire or Pulse socket); over
# SSH there is none, so serve a page instead and let the browser own mic/speakers.
AUDIO_OK=0
if [ -n "${XDG_RUNTIME_DIR:-}" ]; then
  [ -S "$XDG_RUNTIME_DIR/pipewire-0" ] || [ -S "$XDG_RUNTIME_DIR/pulse/server" ] && AUDIO_OK=1
fi

# --- Python venv (nix-provided python + uv) -----------------------------------
# silero-vad's hubconf still calls torch.jit.load, and TorchScript was removed in
# torch 2.11 (docs for torch.jit.load stop at 2.10), so pin torch and torchaudio
# < 2.11; an un-pinned resolve grabs 2.16 and dies with AttributeError. The pair
# must stay matched: transformers imports torchaudio, and a torchaudio built
# against a different torch/CUDA fails to load (_torchaudio.so, libcudart.so.N).
if [ ! -x "$VENV/bin/speech-to-speech" ]; then
  nix shell nixpkgs#python312 nixpkgs#uv -c bash -c "
    cd '$CACHE'
    [ -d '$VENV' ] || uv venv '$VENV' --python python3
    . '$VENV/bin/activate'
    # CPU-only Qwen3-TTS wheel first on Linux without NVIDIA (docs: CUDA note)
    if [ \"$(uname -s)\" = Linux ] && ! command -v nvidia-smi >/dev/null 2>&1; then
      uv pip install 'qwentts-cpp-python==0.3.1+cpu'
    fi
    uv pip install --index-url https://download.pytorch.org/whl/cpu \
      --extra-index-url https://pypi.org/simple \
      'torch<2.11' 'torchaudio<2.11' speech-to-speech
    # speech-to-speech resolves qwentts-cpp-python to the PyPI CUDA wheel; on a
    # machine without NVIDIA put the CPU wheel (same ggml runtime, >=0.5.0 as
    # faster-qwen3-tts[ggml] requires) back. Linux only: the +cpu wheels are
    # manylinux; macOS does not use this backend.
    if [ "$(uname -s)" = Linux ]; then
      uv pip install --no-deps "$QW_URL"
    fi
  "
elif ! "$VENV/bin/python" -c 'import torch.jit as j; j.load; import torchaudio; import transformers' 2>/dev/null \
     || { [ "$(uname -s)" = Linux ] \
          && ! "$VENV/bin/python" -c 'import importlib.metadata as m; assert m.version("qwentts-cpp-python").endswith(("+cpu", "+rocm724"))' 2>/dev/null; }; then
  # venv predates the pin or the pair got mismatched: reinstall both from the
  # CPU index (no CUDA wheels), then drop leftover nvidia cu12 packages.
  nix shell nixpkgs#uv -c bash -c "
    . '$VENV/bin/activate'
    uv pip install --index-url https://download.pytorch.org/whl/cpu \
      --reinstall-package torch --reinstall-package torchaudio \
      'torch==2.10.*' 'torchaudio==2.10.*'
    uv pip install -U huggingface_hub
    if [ \"\$(uname -s)\" = Linux ]; then
      uv pip uninstall qwentts-cpp-python || true
      uv pip install --no-deps "$QW_URL"
      for p in \$(uv pip list 2>/dev/null | awk '\$1 ~ /^nvidia-/ {print \$1}'); do
        uv pip uninstall \"\$p\"
      done
    fi
  "
fi
# shellcheck disable=SC1091
. "$VENV/bin/activate"

# NixOS has no system libstdc++; the manylinux wheels (numpy, qwentts, ...) need
# the nix one plus zlib on LD_LIBRARY_PATH.
if [ "$(uname -s)" = Linux ]; then
  CC_LIB=$(nix build --no-link --print-out-paths nixpkgs#stdenv.cc.cc.lib)
  ZLIB_LIB=$(nix build --no-link --print-out-paths nixpkgs#zlib)
  export LD_LIBRARY_PATH="$CC_LIB/lib:$ZLIB_LIB/lib${LD_LIBRARY_PATH:+:$LD_LIBRARY_PATH}"
fi

# --- LLM: llama-server Vulkan on non-NVIDIA Linux ------------------------------
LLAMA_PID=""
cleanup() { [ -n "$LLAMA_PID" ] && kill "$LLAMA_PID" 2>/dev/null || true
            [ -n "${S2S_PID:-}" ] && kill "$S2S_PID" 2>/dev/null || true; }
trap cleanup EXIT

LLM_ARGS=()
if [ "$(uname -s)" = Linux ] && ! command -v nvidia-smi >/dev/null 2>&1; then
  [ -f "$GGUF" ] || {
    echo "No cached GGUF at $GGUF; run bench-pc.sh first (it downloads the model)."
    exit 1
  }
  nix shell nixpkgs#llama-cpp-vulkan -c llama-server \
    -m "$GGUF" --alias local-qwen --host 127.0.0.1 --port 8080 \
    -ngl all -np 1 -c 8192 -fa on --reasoning off &
  LLAMA_PID=$!
  for _ in $(seq 60); do
    curl -sf http://127.0.0.1:8080/v1/models >/dev/null 2>&1 && break
    sleep 1
  done
  LLM_ARGS=(--llm_backend responses-api --model_name local-qwen
            --responses_api_base_url http://127.0.0.1:8080/v1
            --responses_api_api_key "")
fi

if [ "${SERVE:-0}" = 1 ]; then
  # Realtime server only, reachable from other machines (no audio, no demo UI):
  # what `voice-front-realtime` (modules/workstation/apps/voice-front.nix) runs and
  # what the owner runs by hand for voice-front/realtime-probe.sh. The server has
  # NO authentication and binds to 127.0.0.1 unless told otherwise
  # (RealtimeServerArguments --host/--port), so HOST defaults to 0.0.0.0 here and
  # the firewall must keep it tailnet-only (the NixOS option opens 8765 on
  # tailscale0 only). Override with HOST=<tailnet ip> to bind a single address.
  S2S_HOST=${HOST:-0.0.0.0}
  S2S_PORT=${PORT:-8765}
  case "$S2S_PORT" in '' | *[!0-9]*) echo "PORT must be a number, got '$S2S_PORT'"; exit 1 ;; esac
  echo
  echo "Serving the Realtime API on ws://$S2S_HOST:$S2S_PORT/v1/realtime (no auth; keep it tailnet-only)."
  echo "Probe it:  voice-front/realtime-probe.sh ws://<this host>:$S2S_PORT/v1/realtime"
  echo
  # Background + wait so SIGTERM/SIGINT reach the EXIT trap (it stops llama-server).
  trap 'exit 143' TERM INT
  speech-to-speech serve --host "$S2S_HOST" --port "$S2S_PORT" \
    "${LLM_ARGS[@]+"${LLM_ARGS[@]}"}" &
  S2S_PID=$!
  wait "$S2S_PID"
elif [ "${DEMO:-0}" = 1 ]; then
  # Browser demo: backend in the background, demo UI in the foreground.
  # Open http://localhost:7860 on this machine (browsers only give the page the
  # mic on localhost or HTTPS); from elsewhere use `tailscale serve 7860`.
  [ -d "$CACHE/s2s-src" ] || git clone --depth 1 https://github.com/huggingface/speech-to-speech "$CACHE/s2s-src"
  speech-to-speech serve "${LLM_ARGS[@]+"${LLM_ARGS[@]}"}" &
  S2S_PID=$!
  for _ in $(seq 120); do
    (exec 3<>/dev/tcp/127.0.0.1/8765) 2>/dev/null && break
    sleep 1
  done
  nix shell nixpkgs#nodejs -c bash -c "npm ci --prefix '$CACHE/s2s-src/demo'"
  # demo/requirements.txt pins huggingface_hub<1.0, which downgrades the hub
  # transformers 5.x needs (ResolvedRevision, hub>=1.0) and breaks the backend;
  # install only what the demo server actually adds.
  uv pip install 'fastapi==0.115.6' 'uvicorn[standard]==0.34.0' 'httpx2==2.16.0' 'certifi>=2026.10.19'
  echo
  echo "Demo on http://localhost:7860 (backend ws://localhost:8765/v1/realtime)."
  echo
  SPEECH_TO_SPEECH_URL=ws://localhost:8765/v1/realtime \
    "$VENV/bin/uvicorn" --app-dir "$CACHE/s2s-src/demo" server:app --port 7860
elif [ "$AUDIO_OK" = 1 ]; then
  echo
  echo "Talking now; Ctrl+C stops. On speakers add --echo-cancellation yourself."
  echo "Report: first-word latency after you stop, and whether turn-taking stalls."
  echo
  # shellcheck disable=SC2086
  speech-to-speech local "${LLM_ARGS[@]+"${LLM_ARGS[@]}"}" \
    --tool-module "$SCRIPT_DIR/hermes_tools.py"
else
  echo
  echo "No audio backend in this session (SSH?): serving instead."
  echo "Open the browser demo (demo/README.md) or connect a Realtime client to"
  echo "  ws://127.0.0.1:8765/v1/realtime   (client: speech-to-speech talk --url ...)"
  echo
  # shellcheck disable=SC2086
  speech-to-speech serve "${LLM_ARGS[@]+"${LLM_ARGS[@]}"}"
fi
