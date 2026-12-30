{
  config,
  lib,
  upkgs,
  hostPlatform,
  ...
}:
# Archipelago multi-game randomizer (`programs.games.archipelago.enable`): the launcher,
# with the generator, server and game clients. From nixpkgs-unstable, to keep up with the
# version archipelago.gg runs.
#
# It is a Kivy program and runs through XWayland. Where XWayland windows are drawn at 1x
# (steam-scaling.nix) it has to scale its own interface: Kivy ignores Xft.dpi, so the
# wrapper sets the density, and a start size to match (Kivy's default is 800x600 pixels).
# The clients it starts inherit both.
lib.optionalAttrs hostPlatform.isLinux {
  options.programs.games.archipelago = {
    enable = lib.mkEnableOption "the Archipelago randomizer launcher (modules/workstation/games/archipelago.nix)";
  };

  config =
    let
      scale = config.programs.games.steamScale;
      px = n: toString (builtins.floor (n * scale + 0.5));
      scaled = upkgs.archipelago.overrideAttrs (old: {
        # Sizes that upstream wrote in raw pixels, which ignore the density: the logos, the
        # loading screen, message boxes, and the rows of the Options Creator (Kivy's default
        # height, 100 pixels), whose text and buttons overlapped.
        postInstall = (old.postInstall or "") + ''
          data=$out/lib/opt/Archipelago/data
          chmod -R u+w $data
          substituteInPlace $data/launcher.kv \
            --replace-fail 'size: (48, 48)' 'size: (dp(48), dp(48))' \
            --replace-fail 'size: 512, 512' 'size: dp(512), dp(512)' \
            --replace-fail 'size: 550, 550' 'size: dp(550), dp(550)'
          substituteInPlace $data/client.kv \
            --replace-fail 'self.content.texture_size[1] + 80' 'self.content.texture_size[1] + dp(80)'
          cat >> $data/optionscreator.kv <<'EOF'

          <MDExpansionPanelContent>:
              on_children: [setattr(row, "height", dp(100)) for row in self.children if row.size_hint_y is None and row.height == 100]
          EOF

          wrapProgram $out/bin/archipelago \
            --set-default KIVY_METRICS_DENSITY ${toString scale} \
            --set-default KCFG_GRAPHICS_WIDTH ${px 800} \
            --set-default KCFG_GRAPHICS_HEIGHT ${px 600}
        '';
      });
      # The same condition as steam-scaling.nix.
      xwaylandUnscaled = config.programs.games.enable && scale != null;
    in
    lib.mkIf (config.programs.games.archipelago.enable && !hostPlatform.isServer) {
      environment.systemPackages = [ (if xwaylandUnscaled then scaled else upkgs.archipelago) ];
    };
}
