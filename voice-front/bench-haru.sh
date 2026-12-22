#!/usr/bin/env bash
# Haru-4B (full-duplex: listens and speaks at once) via speech.cpp.
# WEAR HEADPHONES: it hears itself through the speakers otherwise.
#
# PC (hephaestus): `speech` already ships with the Haru module
#   (workstation.haru.enable in olympus-workstations).
# Mac: install the macOS Metal release of speech.cpp first:
#   https://github.com/nyosegawa/speech.cpp/releases  (0.11.0 or later)
#
# TYPE overrides the quant: q8_0 (6.6 GB file, ~6.9 GB peak) or q6_k
# (5.6 GB file, ~5.9 GB peak). Default: q8_0 on the PC (16 GB VRAM holds it
# with room for the KV cache), q6_k on a 16 GB Mac.
set -euo pipefail

TYPE=${TYPE:-}
if [ -z "$TYPE" ]; then
  case "$(uname -s)" in
    Darwin) TYPE=q6_k ;;
    *)      TYPE=q8_0 ;;
  esac
fi

if ! command -v speech >/dev/null 2>&1; then
  echo "speech.cpp not found (nixpkgs does not package it)."
  echo "  PC: it ships with the Haru module (workstation.haru.enable)."
  echo "  Mac: install the macOS Metal release from"
  echo "     https://github.com/nyosegawa/speech.cpp/releases (>= 0.11.0)"
  exit 1
fi

speech devices || true
echo
echo "First run downloads haru-4b:$TYPE (~$TYPE file) into ~/.cache/speech.cpp/models."

# `speech talk --live` needs an audio backend in this session (PipeWire or
# Pulse socket). Over SSH there is none; serve a page instead and let the
# browser own mic and speakers.
AUDIO_OK=0
if [ -n "${XDG_RUNTIME_DIR:-}" ]; then
  [ -S "$XDG_RUNTIME_DIR/pipewire-0" ] || [ -S "$XDG_RUNTIME_DIR/pulse/server" ] && AUDIO_OK=1
fi

if [ "$AUDIO_OK" = 1 ]; then
  echo "Talking through the mic now; Ctrl+C stops. A conversation that falls"
  echo "more than a second behind stops by itself: stalling is the fail signal."
  echo
  time speech talk "haru-4b:$TYPE" --live
  echo
  echo "Pass: no stall, no lag, sentences complete. Report feel + wall time back."
else
  echo "No audio backend in this session (SSH?): serving a browser page instead."
  echo "The page uses the browser's mic and speakers. Ctrl+C stops; a conversation"
  echo "that falls more than a second behind stops by itself: stalling is the fail."
  echo
  speech serve "haru-4b:$TYPE" --open || speech serve "haru-4b:$TYPE"
fi
