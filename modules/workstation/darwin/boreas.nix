{
  config,
  lib,
  hostPlatform,
  ...
}:
{
  options.darwin.boreas.enable = lib.mkEnableOption "Boreas fan control (macOS)";

  config = lib.optionalAttrs hostPlatform.isDarwin (
    lib.mkIf config.darwin.boreas.enable {
      homebrew.taps = [
        {
          name = "mahirozdin/boreas";
          trusted = true;
        }
      ];
      homebrew.casks = [ "mahirozdin/boreas/boreas" ];

      # Start it at login.
      launchd.user.agents.boreas.serviceConfig = {
        ProgramArguments = [
          "/usr/bin/open"
          "-a"
          "Boreas"
        ];
        RunAtLoad = true;
      };
    }
  );
}
