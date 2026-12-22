#!/usr/bin/env bash
# Run realtime_probe.py from any box with nix. A plain
# `nix shell nixpkgs#python312 nixpkgs#python312Packages.websockets` does NOT put
# websockets on python's path (only python312.withPackages does), so build that.
#   voice-front/realtime-probe.sh ws://hephaestus.tail41ca60.ts.net:8765/v1/realtime
set -euo pipefail
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
exec nix shell --impure --expr \
  '(builtins.getFlake "nixpkgs").legacyPackages.${builtins.currentSystem}.python312.withPackages (p: [ p.websockets ])' \
  -c python "$HERE/realtime_probe.py" "${@:-ws://hephaestus.tail41ca60.ts.net:8765/v1/realtime}"
