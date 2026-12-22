# OpenAI-compatible speech shim on the PC: Qwen3-TTS (whole clip, no streaming
# gaps) and Parakeet STT behind /v1/audio/{speech,transcriptions}, so Hermes's
# Discord voice and the desk front can use the PC's GPU/CPU speech instead of
# cloud providers. The venv and models live in the owner's cache (shared with
# the bench scripts in voice-front/); the firewall keeps the port tailnet-only.
{
  config,
  lib,
  pkgs,
  hostPlatform,
  ...
}:
let
  cfg = config.workstation.voiceFront;
  src = pkgs.stdenvNoCC.mkDerivation {
    pname = "voice-front-src";
    version = "0.1.0";
    src = ../../../voice-front;
    installPhase = ''
      mkdir -p $out
      cp speech_api.py $out/
    '';
  };
  run = pkgs.writeShellScript "voice-front-shim" ''
    export HOST=${cfg.host}
    export PORT=${toString cfg.port}
    export MODEL_DIR=${cfg.cacheDir}
    export SPEECH_API_DIR=${src}
    exec bash ${../../../voice-front/speech-api.sh}
  '';
  # Same wrapper shape as the shim: `bench-speech-to-speech.sh` with SERVE=1 runs
  # only `speech-to-speech serve --host .. --port ..` plus the llama-server LLM.
  runRealtime = pkgs.writeShellScript "voice-front-realtime" ''
    export SERVE=1
    export HOST=${cfg.realtime.host}
    export PORT=${toString cfg.realtime.port}
    export MODEL_DIR=${cfg.cacheDir}
    exec bash ${../../../voice-front/bench-speech-to-speech.sh}
  '';
in
# Linux only: nix-darwin (apollo, atlas) has no networking.firewall option, and a
# missing option errors even under mkIf false (olympus-lib AGENTS.md).
lib.optionalAttrs hostPlatform.isLinux {
  options.workstation.voiceFront = {
    enable = lib.mkEnableOption "the OpenAI-compatible speech shim (Qwen3-TTS + Parakeet) on the tailnet";
    host = lib.mkOption {
      type = lib.types.str;
      default = "0.0.0.0";
      description = "Bind address; the firewall below keeps it tailnet-only.";
    };
    port = lib.mkOption {
      type = lib.types.port;
      default = 8790;
      description = "Port the shim listens on.";
    };
    cacheDir = lib.mkOption {
      type = lib.types.str;
      default = "/home/waayway/.cache/voice-front-bench";
      description = "venv + model cache; reuses the bench downloads.";
    };
    realtime = {
      enable = lib.mkEnableOption "the speech-to-speech OpenAI Realtime server (ws /v1/realtime, no auth) on the tailnet";
      autostart = lib.mkOption {
        type = lib.types.bool;
        default = false;
        description = ''
          Start the Realtime server at boot. Off by default: it holds the GPU and
          RAM, so it is started and stopped from the Quickshell system menu
          (services/VoiceFront.qml) when wanted, e.g. not while gaming.
        '';
      };
      host = lib.mkOption {
        type = lib.types.str;
        default = "0.0.0.0";
        description = "Bind address; the server has no authentication, the firewall below keeps it tailnet-only.";
      };
      port = lib.mkOption {
        type = lib.types.port;
        default = 8765;
        description = "Port the Realtime server listens on.";
      };
    };
  };
  config = lib.mkMerge [
    (lib.mkIf cfg.enable {
      systemd.services.voice-front-shim = {
        description = "OpenAI-compatible speech shim (Qwen3-TTS whole-clip + Parakeet STT)";
        wantedBy = [ "multi-user.target" ];
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        # A unit's PATH has neither: the wrapper runs `bash`, speech-api.sh runs `nix`,
        # and the shim shells out to ffmpeg to encode mp3/opus.
        path = [
          pkgs.bash
          pkgs.ffmpeg
          config.nix.package
        ];
        serviceConfig = {
          User = "waayway";
          ExecStart = run;
          Restart = "always";
          RestartSec = 5;
          Environment = [ "HOME=/home/waayway" ];
        };
      };
      # Tailnet-only: iris (and nothing off-tailnet) may reach the shim.
      networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ cfg.port ];
    })
    # Opt-in, independent of the shim: `speech-to-speech serve` for Realtime clients
    # (the probe in voice-front/realtime_probe.py, later Hermes's Discord voice).
    (lib.mkIf cfg.realtime.enable {
      systemd.services.voice-front-realtime = {
        description = "speech-to-speech OpenAI Realtime server (Silero VAD, Parakeet STT, llama-server LLM, Qwen3-TTS)";
        wantedBy = lib.optional cfg.realtime.autostart "multi-user.target";
        after = [ "network-online.target" ];
        wants = [ "network-online.target" ];
        # The shim's PATH, plus what bench-speech-to-speech.sh calls that a unit
        # lacks: curl (waits for llama-server) and gawk (venv repair).
        path = [
          pkgs.bash
          pkgs.ffmpeg
          pkgs.curl
          pkgs.gawk
          config.nix.package
        ];
        serviceConfig = {
          User = "waayway";
          ExecStart = runRealtime;
          Restart = "always";
          RestartSec = 5;
          Environment = [ "HOME=/home/waayway" ];
        };
      };
      # Tailnet-only: the Realtime API is unauthenticated.
      networking.firewall.interfaces.tailscale0.allowedTCPPorts = [ cfg.realtime.port ];
    })
    # The Quickshell system menu starts and stops the two units (services/VoiceFront.qml),
    # as the desktop user and without a password prompt; nothing else is allowed by this.
    (lib.mkIf (cfg.enable || cfg.realtime.enable) {
      security.polkit.extraConfig = ''
        polkit.addRule(function(action, subject) {
          var units = ["voice-front-realtime.service", "voice-front-shim.service"];
          if (action.id == "org.freedesktop.systemd1.manage-units" &&
              units.indexOf(action.lookup("unit")) >= 0 &&
              subject.user == "waayway" && subject.local && subject.active) {
            return polkit.Result.YES;
          }
        });
      '';
    })
  ];
}
