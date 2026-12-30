{
  config,
  lib,
  pkgs,
  hostPlatform,
  ...
}:
# Nadare (`programs.games.nadare.enable`): launcher for anime games (Genshin Impact, Honkai:
# Star Rail, Wuthering Waves, ...) that brings its own Proton. Unofficial and in beta.
#
# The Flatpak from the project's own signed repository: it is what upstream recommends on
# NixOS (their AppImage does not start there), it is not in nixpkgs, and it updates with the
# other Flatpaks (apps/flatpak.nix). It sees ~/Games and mounted drives, not the rest of the
# home folder.
#
# Nadare cannot start games through a wrapper itself. With gamescope, either
# `programs.games.nadare.scopebuddyGames`, which adds "<title> (ScopeBuddy)" to the app menu, or
# a Steam shortcut made by Nadare, launch options with `scb -- %command%` in
# front of what is there (`run io.github.frostlinuxdev.Nadare launch -p <profile>`).
# scopebuddy_home.nix leaves the Steam overlay out for these.
lib.optionalAttrs hostPlatform.isLinux {
  options.programs.games.nadare = {
    enable = lib.mkEnableOption "the Nadare launcher for anime games (modules/workstation/games/nadare.nix)";
    scopebuddyGames = lib.mkOption {
      type = lib.types.attrsOf lib.types.str;
      default = { };
      example = {
        silverpalace = "Silver Palace";
      };
      description = ''
        Games that get an app menu entry starting them through ScopeBuddy: Nadare profile name
        (`flatpak run io.github.frostlinuxdev.Nadare list`) to title.
      '';
    };
  };

  config = lib.mkIf (config.programs.games.nadare.enable && !hostPlatform.isServer) {
    environment.systemPackages = lib.mapAttrsToList (
      profile: title:
      pkgs.makeDesktopItem {
        name = "nadare-scopebuddy-${profile}";
        desktopName = "${title} (ScopeBuddy)";
        comment = "Start ${title} from Nadare in gamescope";
        exec = "scb -- flatpak run io.github.frostlinuxdev.Nadare launch -p ${profile}";
        icon = "io.github.frostlinuxdev.Nadare";
        categories = [ "Game" ];
      }
    ) config.programs.games.nadare.scopebuddyGames;
    services.flatpak.packages = [
      {
        flatpakref = "https://flatpak.nadare.app/nadare.flatpakref";
        sha256 = "16l0m5n1n1rwdaiw3qpc8s41x1fhjcfk85pavxcmz974p654r3wr";
      }
    ];
  };
}
