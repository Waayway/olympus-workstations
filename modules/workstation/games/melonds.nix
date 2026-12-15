{
  config,
  lib,
  pkgs,
  hostPlatform,
  ...
}:
# Nintendo DS (`programs.games.melonds.enable`): melonDS. BIOS/firmware dumps are optional
# (it has a built-in replacement) and are set in its Config menu, not here.
lib.optionalAttrs hostPlatform.isLinux {
  options.programs.games.melonds = {
    enable = lib.mkEnableOption "the melonDS Nintendo DS emulator (modules/workstation/games/melonds.nix)";
  };

  config = lib.mkIf (config.programs.games.melonds.enable && !hostPlatform.isServer) {
    environment.systemPackages = [ pkgs.melonds ];
  };
}
