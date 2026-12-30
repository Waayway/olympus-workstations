{
  config,
  lib,
  pkgs,
  hostPlatform,
  ...
}:
# GameCube and Wii (`programs.games.dolphin.enable`): Dolphin. Its udev rules give the
# logged-in user access to the GameCube controller adapter and Wii Remotes over Bluetooth.
#
# The Steam Controller's gyro needs no DSU server: Dolphin's SDL reads it directly. Started
# as a non-Steam game, two things get in the way, and the wrapper fixes both:
# - Steam lists the real controller in SDL_GAMECONTROLLER_IGNORE_DEVICES, which leaves only
#   a virtual Xbox pad without motion. The wrapper unsets it.
# - Steam turns the gyro off when it activates its layout for Dolphin, just after SDL turned
#   it on, and SDL never repeats that. The patched SDL does, every 3 seconds. It comes in
#   through LD_LIBRARY_PATH so that Dolphin itself still comes from the binary cache.
#
# Archipelago clients find Dolphin by its process name, "dolphin-emu", but the wrapper from
# nixpkgs runs a file called .dolphin-emu-wrapped. The name comes from the path that is
# executed, so this wrapper replaces the one from nixpkgs (same arguments, read back from it)
# and starts the program through a symlink with the right name.
let
  sdl3 = pkgs.sdl3.overrideAttrs (old: {
    patches = (old.patches or [ ]) ++ [ ./sdl3-triton-keep-imu-on.patch ];
  });
  dolphin = pkgs.symlinkJoin {
    name = "dolphin-emu-steam-controller-${pkgs.dolphin-emu.version}";
    paths = [ pkgs.dolphin-emu ];
    nativeBuildInputs = [
      pkgs.makeWrapper
      pkgs.binutils-unwrapped
    ];
    postBuild = ''
      mkdir -p $out/libexec
      ln -s ${pkgs.dolphin-emu}/bin/.dolphin-emu-wrapped $out/libexec/dolphin-emu
      rm $out/bin/dolphin-emu

      makeCWrapper() {
        shift # the program that the nixpkgs wrapper starts
        makeWrapper $out/libexec/dolphin-emu $out/bin/dolphin-emu "$@" \
          --unset SDL_GAMECONTROLLER_IGNORE_DEVICES \
          --prefix LD_LIBRARY_PATH : ${lib.getLib sdl3}/lib
      }
      eval "$(${pkgs.makeBinaryWrapper.extractCmd} ${pkgs.dolphin-emu}/bin/dolphin-emu)"
      # Fails the build if nixpkgs changes its kind of wrapper.
      test -x $out/bin/dolphin-emu
    '';
  };
in
lib.optionalAttrs hostPlatform.isLinux {
  options.programs.games.dolphin = {
    enable = lib.mkEnableOption "the Dolphin GameCube/Wii emulator (modules/workstation/games/dolphin.nix)";
  };

  config = lib.mkIf (config.programs.games.dolphin.enable && !hostPlatform.isServer) {
    environment.systemPackages = [ dolphin ];
    services.udev.packages = [ pkgs.dolphin-emu ];
  };
}
