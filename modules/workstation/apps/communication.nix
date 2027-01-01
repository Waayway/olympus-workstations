args@{
  pkgs,
  upkgs,
  tools,
  ...
}:
let
  # Discord 1.0.171 dropped the old module updater that found modules in
  # ~/.config/discord/<version>/modules, where nixpkgs stages them; it now only looks
  # in build_info.json's localModulesRoot (else "Cannot find module
  # 'discord_desktop_core'" at start). Point that at the modules in the store and
  # turn the updater off. Drop this once nixpkgs does the same.
  discordUnwrapped = upkgs.discord.unwrappedDiscord.overrideAttrs (old: {
    postInstall = (old.postInstall or "") + ''
      info=$out/opt/Discord/resources/build_info.json
      ${upkgs.jq}/bin/jq --arg modules "$out/opt/Discord/modules" \
        '. + { disableUpdater: true, localModulesRoot: $modules }' "$info" > build_info.json
      install -m 644 build_info.json "$info"
    '';
  });
  discord = upkgs.discord.override { unwrappedDiscord = discordUnwrapped; };
in
tools.mkAppCategory args {
  name = "communication";
  apps = {
    discord = {
      # From nixpkgs-unstable on Linux: the 26.05 package patchelfs the Discord binary, so
      # Krisp refuses to load (KRISP_INIT_ERROR_UNSIGNED). Unstable runs the unpatched
      # binary in an FHS env and ships the modules (discord_krisp included) from Nix.
      # Phoenix, Discord's new Rust client (Nitro early access), is a separate package
      # beside it: the in-app "Switch to Phoenix" needs the updater, which is off here.
      linux = [
        discord
        upkgs.discord-phoenix
      ];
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
