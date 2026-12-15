{
  config,
  lib,
  pkgs,
  hostPlatform,
  ...
}:
# Minecraft (`programs.games.minecraft.enable`): Prism Launcher, for vanilla and modpacks
# (Modrinth, CurseForge). The nixpkgs package brings its own Java runtimes.
lib.optionalAttrs hostPlatform.isLinux {
  options.programs.games.minecraft = {
    enable = lib.mkEnableOption "Minecraft through Prism Launcher (modules/workstation/games/minecraft.nix)";
  };

  config = lib.mkIf (config.programs.games.minecraft.enable && !hostPlatform.isServer) {
    environment.systemPackages = [ pkgs.prismlauncher ];
  };
}
