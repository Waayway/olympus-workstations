{
  pkgs,
  lib,
  hostPlatform,
  ...
}:
# USB sticks and other removable drives: mounted on plug-in under /run/media/<user>/
# and listed in Nemo's sidebar.
# - udisks2 does the mounting (polkit lets the active local session mount removable
#   drives without a password).
# - gvfs's udisks2 volume monitor is what Nemo (GIO) lists drives from.
# - udiskie mounts each new drive and sends a notification. It starts from the
#   Hyprland autostart file: the session has no graphical-session.target, so a
#   home-manager service bound to it would never start.
lib.optionalAttrs hostPlatform.isLinux {
  config = lib.mkIf (!hostPlatform.isServer) {
    services.udisks2.enable = true;
    services.gvfs.enable = true;

    environment.systemPackages = [ pkgs.udiskie ];
    workstation.autostart = [ "udiskie --automount --notify --no-tray" ];
  };
}
