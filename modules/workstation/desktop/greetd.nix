{
  pkgs,
  lib,
  hostPlatform,
  ...
}:
lib.optionalAttrs hostPlatform.isLinux (
  let
    tuigreet = "${pkgs.tuigreet}/bin/tuigreet";
    session = "${pkgs.hyprland}/bin/start-hyprland";
  in
  {
    # Workstation-only: skipped on servers (type = "server").
    config = lib.mkIf (!hostPlatform.isServer) {
      # Enable Display Manager
      services.greetd = {
        enable = true;

        # No initial_session (autologin): the password typed in tuigreet is what unlocks
        # the GNOME "Login" keyring, through greetd's PAM service. That keyring holds the
        # password of the Default Keyring, so one password opens both. With autologin,
        # hyprlock and then each keyring asked for it separately. Needs the Login
        # keyring's password to be the account password.
        settings = {
          default_session = {
            command = "${tuigreet} --greeting 'Welcome to NixOS!' --asterisks --remember --time --cmd ${session}";
            user = "greeter";
          };
        };
      };
    };
  }
)
