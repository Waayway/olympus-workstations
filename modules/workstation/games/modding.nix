{
  config,
  lib,
  pkgs,
  upkgs,
  hostPlatform,
  ...
}:
# Game modding on a workstation with games (`programs.games.enable`). Limo is the mod
# manager (BG3 and others): native, open source, NexusMods API (updates, downloads) and
# LOOT. Its desktop entry handles nxm:// links, so "Mod Manager Download" on NexusMods
# opens it. BG3 runs the Windows build under Proton. Limo only places files, with two Case
# Matching Deployers (hard links): .pak mods into the prefix's
# AppData/Local/Larian Studios/Baldur's Gate 3/Mods/, and bin/ and Data/ mods (Script
# Extender, NativeModLoader, loose textures) into the game folder. Limo's Baldurs Gate 3
# Deployer is not used: it writes modsettings.lsx in a pre-Patch-7 format. Instead
# ~/limo/bg3-loadorder.py writes it (categories, dependencies first) before every launch,
# from ScopeBuddy (games/scopebuddy_home.nix), and as a tool in Limo.
#
# OptiTux (pkgs/optitux) installs OptiScaler per game, by hand: it lists the Steam,
# Heroic and Lutris games, downloads OptiScaler releases and copies one into the game's
# exe folder (originals backed up in OptiScalerBackup/). ScopeBuddy then sets the DLL
# override that Wine needs for it (scb.conf), so no launch option changes.
#
# Satisfactory Mod Manager installs mods from ficsit.app, with their dependencies and the
# Satisfactory Mod Loader; its desktop entry handles smmanager:// links ("Install" on the
# site). From nixpkgs-unstable: 26.05 is still on 3.0.7.
lib.optionalAttrs hostPlatform.isLinux {
  config = lib.mkIf (config.programs.games.enable && !hostPlatform.isServer) {
    environment.systemPackages = [
      pkgs.limo
      pkgs.optitux
      upkgs.satisfactorymodmanager
    ];
  };
}
