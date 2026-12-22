# OpenAI-compatible speech shim on the PC: Qwen3-TTS (whole clip, no streaming
# gaps) and Parakeet STT behind /v1/audio/{speech,transcriptions}, so Hermes's
# Discord voice and the desk front can use the PC's GPU/CPU speech instead of
# cloud providers. The venv and models live in the owner's cache (shared with
# the bench scripts in voice-front/); the firewall keeps the port tailnet-only.
{ config, lib, pkgs, hostPlatform, ... }:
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
  };
  config = lib.mkIf cfg.enable {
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
  };
}
