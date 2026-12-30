{
  pkgs,
  lib,
  hostPlatform,
  ...
}:
# Keychron keyboards, mice and their 2.4G dongles (vendor 3434): gives the logged-in user
# their hidraw nodes (uaccess), which https://launcher.keychron.com needs to talk to them
# over WebHID. That is Chromium only: Firefox has no WebHID. Connect the keyboard by cable.
lib.optionalAttrs hostPlatform.isLinux {
  config = lib.mkIf (!hostPlatform.isServer) {
    services.udev.packages = [ pkgs.keychron-udev-rules ];
  };
}
