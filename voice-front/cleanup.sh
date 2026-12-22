#!/usr/bin/env bash
# Remove everything the bench scripts downloaded or created.
#
#   --yes   don't ask
#   --all   also wipe the shared Hugging Face hub cache (~/.cache/huggingface),
#           which other tools may use; only pass this if nothing else needs it
#
# Default scope: the bench venv/models/clone, Haru's model cache, the AmphionLive
# bundles, the silero-vad torch-hub cache, the AmphionLive clone left in the cwd,
# and any bench server processes still running.
set -euo pipefail

YES=0
ALL=0
for a in "$@"; do
  case "$a" in
    --yes) YES=1 ;;
    --all) ALL=1 ;;
    *) echo "unknown argument: $a (want --yes or --all)"; exit 1 ;;
  esac
done

CACHE="$HOME/.cache"
TARGETS=(
  "$CACHE/voice-front-bench"   # s2s venv, GGUF model, s2s-src clone, bench logs
  "$CACHE/speech.cpp"          # Haru-4B GGUF models
  "$CACHE/amphionlive-mlx"     # AmphionLive MLX bundles + Kokoro weights
  "$CACHE/torch/hub"           # silero-vad hub cache
  "./AmphionLive"              # clone made by bench-amphionlive-mac.sh in the cwd
  "./bench-mac.log"
)
[ "$ALL" = 1 ] && TARGETS+=("$CACHE/huggingface")

# Stop bench servers first, but only bench ones: the patterns match paths inside
# the bench cache, so unrelated llama-server/speech processes survive.
pkill -f "voice-front-bench/qwen3" 2>/dev/null || true
pkill -f "voice-front-bench/s2s-venv" 2>/dev/null || true
pkill -f "voice-front-bench/s2s-src" 2>/dev/null || true

EXISTING=()
for t in "${TARGETS[@]}"; do
  [ -e "$t" ] && EXISTING+=("$t")
done
if [ "${#EXISTING[@]}" -eq 0 ]; then
  echo "Nothing to clean."
  exit 0
fi

echo "Will remove:"
for t in "${EXISTING[@]}"; do
  du -sh "$t" 2>/dev/null || echo "  $t"
done

if [ "$YES" != 1 ]; then
  printf 'Remove all of the above? [y/N] '
  read -r ans
  case "$ans" in y|Y) ;; *) echo "Aborted."; exit 1 ;; esac
fi

TOTAL_KB=0
for t in "${EXISTING[@]}"; do
  s=$(du -sk "$t" 2>/dev/null | cut -f1 || echo 0)
  TOTAL_KB=$((TOTAL_KB + s))
done
rm -rf -- "${EXISTING[@]}"
echo "Removed ${#EXISTING[@]} paths, roughly $((TOTAL_KB / 1024 / 1024)) GiB."
[ "$ALL" = 1 ] || echo "Kept ~/.cache/huggingface (pass --all to wipe it too)."
