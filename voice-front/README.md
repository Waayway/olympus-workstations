# Voice-front bench

Measures whether a local conversational model is fast enough to front a full-duplex
voice pipeline on your machines. The front model only talks to you; every real task
is delegated to the Hermes agent on iris over its API server (loopback, SSH tunnel).

## What to run

| Machine | Script | Model |
|---|---|---|
| PC with RX 9070 XT (hephaestus) | `bench-pc.sh` | Qwen3-4B-Instruct Q4_K_M, llama.cpp Vulkan |
| MacBook (Apple Silicon, 12 GB+) | `bench-mac.sh` | same model, 4-bit, MLX |
| Any machine (cascade, Realtime protocol) | `bench-speech-to-speech.sh` | huggingface/speech-to-speech: Parakeet STT + LLM + Qwen3-TTS |

Both scripts print tokens/second for the same prompt. Pass mark: **>= 25 tok/s**
(a ~100-token spoken reply then finishes in under 4 s of model time, which keeps
the conversation snappy). Below ~12 tok/s the front feels laggy; consider a smaller
model or the 8B variant only on the PC.

Results so far (Qwen3-4B, same prompt):

| Host | Gen tok/s | Prompt tok/s | Peak mem |
|---|---:|---:|---:|
| PC, 9070 XT, Vulkan | 140.2 | 822.8 | — |
| atlas (work Mac, MLX) | 169.7 | 548.5 | 2.54 GB |
| apollo (personal Mac, MLX, lower specs) | 64.6 | 187.3 | 2.54 GB |

All three clear the 25 tok/s pass mark. atlas is the primary Mac, apollo the
fallback; the app targets all three from one codebase.

## Full-duplex candidates (talk-to-me front, v2)

The v1 app is turn-taking with barge-in. These are the models that listen and
speak at once, benched separately because they change the feel of the front:

| Model | Duplex | Runs on your hardware | Size / peak | Script |
|---|---|---|---|---|
| Haru-4B (speech.cpp) | yes, 133 ms frames | PC Vulkan, Mac Metal | Q8_0 6.6 GB / 6.9 GB peak; Q6_K 5.6 / 5.9 | `bench-haru.sh` |
| AmphionLive-1.0 1.7B/4B/9B (MLX) | yes, interruptible | Mac only, 16 GB+ | 4B ~5.5 GB peak | `bench-amphionlive-mac.sh` |
| Moshi / PersonaPlex 7B | yes | no: PyTorch, ~24 GB, NVIDIA A100/H100 | — | skipped |
| Qwen3-Omni | no (turn-based) | — | — | skipped |

Haru-4B already runs on hephaestus through the workstation Haru module
(`speech talk haru-4b:q8_0 --live`); `bench-haru.sh` wraps it and picks a safe
quant per machine. AmphionLive's Mac path needs its repo + `mac/install.sh`;
the script does clone/install/download for you.

Pass marks for duplex models are qualitative: no stall, no lag, interruption
works. A conversation that falls more than a second behind stops by itself, so
a stall is the fail signal.

## After the bench

1. Paste both outputs back to the agent; it picks the better host.
2. Next step (agent writes the brief): the voice-front service — local STT + the
   front model + local TTS, one `delegate_to_hermes` tool that calls the iris API
   server through an SSH tunnel, and Discord webhook posts for updates.

## Tools: post to a channel, delegate to Hermes

`hermes_tools.py` is a tool module for the packaged Realtime client; the bench
script passes it with `--tool-module` when it talks through the local mic.
Two tools:

- `post_to_channel(text)` — posts a short message to a Discord channel through
  a webhook (channel settings → integrations → webhooks). Needs
  `DISCORD_WEBHOOK_URL`.
- `delegate_to_hermes(task)` — hands a real task to the Hermes agent on iris
  through its API server. Needs `HERMES_API_KEY` (the 1Password `iris-api-server`
  credential) and the SSH tunnel up in another shell:
  `ssh -N -L 8642:127.0.0.1:8642 iris@iris`. `HERMES_URL` defaults to
  `http://127.0.0.1:8642/v1`.

Export the two variables before running the script; the tools read them at
start. Missing either degrades to a spoken error, not a crash.

`ROCM=1` puts Qwen3-TTS on the GPU (ROCm 7.24 wheel) instead of CPU — try it
when the CPU voice drops; it needs ROCm userland on the host, and if the wheel
fails to load, rerun without `ROCM`.

## Cleanup

`cleanup.sh` removes everything the benches downloaded or created: the bench venv,
GGUF model and `s2s-src` clone (`~/.cache/voice-front-bench`), Haru's models
(`~/.cache/speech.cpp`), the AmphionLive bundles (`~/.cache/amphionlive-mlx`), the
silero torch-hub cache, the `AmphionLive` clone left in the cwd, and any bench server
processes still running. It asks first; `--yes` skips the question, `--all` also wipes
the shared `~/.cache/huggingface` (other tools may use it — leave it alone unless you
know nothing else needs it).

## Notes

- Everything tool-wise comes from nix: `nixpkgs#uv` via `nix shell` on the Macs
  (mlx-lm and the hf CLI are PyPI wheels uvx fetches into a venv), and
  `llama-cpp-vulkan` from nixpkgs on the PC. If `llama-cpp-vulkan` fails, try
  `nixpkgs#llama-cpp` with `-dulkan` or report the error.
- speech.cpp (Haru) is not in nixpkgs: on the PC it ships with the Haru module,
  on a Mac install the macOS Metal release from the speech.cpp releases page.
- `DEMO=1 bench-speech-to-speech.sh` runs the backend plus the upstream browser demo
  (http://localhost:7860; the page needs localhost or HTTPS for the mic).
  `bench-speech-to-speech.sh` builds a venv in `~/.cache/voice-front-bench/s2s-venv`
  (nix-provided python312 + uv). On the PC (no NVIDIA) it starts a llama-server
  Vulkan process for the LLM and needs the GGUF from `bench-pc.sh` cached first;
  STT and TTS run on CPU wheels there. Over SSH it serves instead of using local
  audio, like `bench-haru.sh`.
- First runs download models (~5 GB PC, ~2.5 GB Mac); later runs are offline.
- Nothing here is installed system-wide; models live in `~/.cache/voice-front-bench`.

## Realtime server + compatibility probe

Hermes's Discord voice would talk to the speech-to-speech server over the OpenAI
Realtime protocol (WebSocket `/v1/realtime`, port 8765, **no auth**). `serve` binds
to 127.0.0.1 by default (`--host`/`--port`, see upstream
`arguments_classes/realtime_server_arguments.py`), so reaching it from iris needs
an explicit bind plus a tailnet-only firewall hole.

On the PC, one line (builds the venv on first run, starts llama-server for the LLM,
then `speech-to-speech serve --host 0.0.0.0 --port 8765`; Ctrl+C stops both):

```sh
SERVE=1 bash voice-front/bench-speech-to-speech.sh
```

`HOST=<tailnet ip>` binds one address, `PORT=` changes the port. A hand-run server
is only reachable from other tailnet machines if the NixOS firewall allows 8765 on
`tailscale0`; the persistent way is the opt-in module option (default off), which
runs the same thing as the `voice-front-realtime` systemd service and opens 8765 on
`tailscale0` only:

```nix
workstation.voiceFront.realtime.enable = true;
```

Then, from any machine with nix (the wrapper builds `python312.withPackages
[ websockets ]`; the shorter `nix shell nixpkgs#python312
nixpkgs#python312Packages.websockets -c python ...` leaves python without the module):

```sh
voice-front/realtime-probe.sh ws://hephaestus.tail41ca60.ts.net:8765/v1/realtime
```

`realtime_probe.py` tries three handshakes (no subprotocol, `realtime`,
`xai-client-secret.probe`), a Grok-shaped and a GA-shaped `session.update`, a
`force_message` conversation item, a `response.create` with per-response
instructions (counts audio deltas, captures the transcript and the `response.done`
status) and one second of 16 kHz silence, then prints a table and a one-line JSON
report. The first reply after a cold start loads models, so it waits up to
`--response-timeout` (60 s). `python voice-front/test_realtime_probe.py` (same nix
shell) tests it against local fake servers.
