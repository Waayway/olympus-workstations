args@{
  pkgs,
  lib,
  tools,
  ...
}:
let
  # Strata (github.com/Niko1221/Strata): desktop app that runs large language models
  # locally. Upstream ships only an AppImage, without an engine: on its first start the app
  # downloads the one for the graphics card to ~/.local/share/strata, and that runs inside
  # this same FHS environment. Update the app by bumping version and hash here (the store is
  # read-only, so its own app update cannot work; engine updates from the app do).
  strataVersion = "0.2.48";
  strataSrc = pkgs.fetchurl {
    url = "https://github.com/Niko1221/Strata/releases/download/v${strataVersion}/Strata-${strataVersion}-linux-x86_64.AppImage";
    hash = "sha256-Kk5TZvP9/rxPBAMF/uzikp3QW/czLnNr8EwM0PWu+u0=";
  };
  strataContents = pkgs.appimageTools.extract {
    pname = "strata";
    version = strataVersion;
    src = strataSrc;
  };
  strata = pkgs.appimageTools.wrapType2 {
    pname = "strata-desktop";
    version = strataVersion;
    src = strataSrc;
    extraInstallCommands = ''
      install -Dm644 ${strataContents}/Strata.desktop $out/share/applications/strata-desktop.desktop
      install -Dm644 ${strataContents}/usr/share/icons/hicolor/512x512/apps/strata-desktop.png \
        $out/share/icons/hicolor/512x512/apps/strata-desktop.png
    '';
  };
in
tools.mkAppCategory args {
  name = "ai";
  apps = {
    claude.darwinCasks = [ "claude" ];
    claude-code.darwinCasks = [ "claude-code" ];
    # Extra Claude Desktop launchers with their own login (work + personal
    # side by side). The brew only installs the command; run `claude-fix`
    # once to create the launchers in ~/Applications.
    claude-fix.darwinConfig = {
      homebrew.taps = [
        {
          name = "sarhej/claude-fix";
          trusted = true;
        }
      ];
      homebrew.brews = [ "sarhej/claude-fix/claude-fix" ];
    };
    opencode = {
      linux = [ pkgs.opencode ];
      darwinPkgs = [ pkgs.opencode ];
      darwinCasks = [ "opencode-desktop" ];
    };
    codex.darwinCasks = [ "codex" ];
    lm-studio.darwinCasks = [ "lm-studio" ];
    ollama.darwinCasks = [ "ollama-app" ];
    strata.linux = lib.optionals pkgs.stdenv.hostPlatform.isx86_64 [ strata ];
  };
}
