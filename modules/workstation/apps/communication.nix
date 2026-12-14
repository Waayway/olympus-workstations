args@{ pkgs, tools, ... }:
tools.mkAppCategory args {
  name = "communication";
  apps = {
    discord = {
      linux = [ pkgs.discord ];
      # The nixpkgs darwin build adds the Discord modules into the .app after signing,
      # so macOS reports "Discord.app is damaged" (invalid sealed resources). The cask
      # ships Discord's own signed, notarised app.
      darwinCasks = [ "discord" ];
    };
    telegram = {
      linux = [ pkgs.telegram-desktop ];
      darwinCasks = [ "telegram" ];
    };
    element = {
      linux = [ pkgs.element-desktop ];
      darwinCasks = [ "element" ]; # nixpkgs darwin build is flaky on aarch64
    };
  };
}
