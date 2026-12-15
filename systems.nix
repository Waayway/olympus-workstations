# The four machines in this repo: atlas, apollo (nix-darwin) and hermes, hephaestus
# (NixOS), built from hosts/workstations/ through olympus-lib's builders. Read top
# to bottom: every name is defined before it is used.
{ inputs }:
let
  inherit (inputs) nixpkgs olympus-lib;
  inherit (nixpkgs) lib;

  version = "26.05";

  # The git URL the Lodestar agent on every host of this repo fetches its flake
  # from (modules/common/lodestar/agent.nix, through olympus-lib's `fleet`).
  repoUrl = "https://github.com/Waayway/olympus-workstations";

  # Not in nixpkgs, packaged locally (pkgs/, out of modules/ so umport doesn't pick
  # them up as modules): speech-cpp (modules/workstation/apps/haru.nix, hephaestus) and
  # optitux (modules/workstation/games/modding.nix).
  overlays = [
    (final: _prev: {
      speech-cpp = final.callPackage ./pkgs/speech-cpp/package.nix { };
      optitux = final.callPackage ./pkgs/optitux/package.nix { };
    })
  ];

  # This repo's own tools (tools/mkAppCategory.nix), merged with the lib's generic
  # tools (color, fleetFrom) so every module — lib's and this repo's — gets one
  # `tools` specialArg with both. olympus-lib's own mkSystem closes over its own
  # tools internally (for `tools.color`/`tools.fleetFrom`, the builder's own use);
  # this merged attrset reaches every module through `extraSpecialArgs.tools` below.
  tools = olympus-lib.tools // (import ./tools { inherit lib; });

  # mkDarwin lives in this repo (lib/mkDarwin.nix): it only touches
  # `inputs.nix-darwin`/`nix-homebrew`, both workstation-only. Closed over the same
  # tools/builders/nixosModules.common as olympus-lib's own mkSystem.
  mkDarwin = (import ./lib/mkDarwin.nix) {
    inherit nixpkgs version tools;
    builders = {
      inherit (olympus-lib.lib) umport importCurDir mkHome;
    };
    nixosModules = olympus-lib.nixosModules;
  };

  # name -> host attrs (system, user, type, options, config, ...) from hosts/workstations/.
  hosts = olympus-lib.lib.discoverHosts { inherit lib; } ./hosts;

  isDarwinHost = host: lib.hasSuffix "darwin" host.system;
  nixosHosts = lib.filterAttrs (_: host: !(isDarwinHost host)) hosts;
  darwinHosts = lib.filterAttrs (_: host: isDarwinHost host) hosts;

  # Every host of this repo gets its own module tree (modules/workstation.nix) and
  # home-manager tree (modules/home.nix) on top of olympus-lib's common modules.
  builderArgs = {
    inherit inputs repoUrl overlays;
    extraModules = [ ./modules/workstation.nix ];
    extraSpecialArgs = { inherit tools; };
    extraHomeArgs = {
      homeEntry = ./modules/home.nix;
    };
  };

  mkSystem = olympus-lib.lib.mkSystem builderArgs;
  mkDarwinHost = mkDarwin builderArgs;

  nixosConfigurations = lib.mapAttrs mkSystem nixosHosts;
  darwinConfigurations = lib.mapAttrs mkDarwinHost darwinHosts;
in
{
  inherit nixosConfigurations darwinConfigurations;
}
