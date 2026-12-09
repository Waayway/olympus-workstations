# The nix-darwin builder, rewritten the same way olympus-lib's lib/mkSystem.nix was:
# closed over this repo's own nixpkgs/tools/builders/nixosModules (bound once in
# flake.nix); this repo calls the returned function with its own `inputs` (so
# `inputs.self`, `inputs.nixpkgs-unstable`, `inputs.opnix`, `inputs.lodestar`,
# `inputs.nix-darwin` resolve to this repo's lock), its own `overlays` and
# `extraModules` (modules/workstation.nix). `tools` is the merge of the lib's
# generic tools (color, fleetFrom) and this repo's own (mkAppCategory, see
# systems.nix) — mkDarwin only calls tools.color/tools.fleetFrom itself, but every
# module gets the merged attrset as its `tools` specialArg.
{
  nixpkgs,
  version,
  tools,
  builders,
  nixosModules,
}:
{
  inputs,
  # The git URL the Lodestar agent on every host of the calling repo fetches its flake from.
  repoUrl,
  overlays ? [ ],
  extraModules ? [ ],
  extraSpecialArgs ? { },
  extraHomeArgs ? { },
}:
name: hostAttrs:
let

  system = hostAttrs.system;
  user = hostAttrs.user;

  upkgs = import inputs.nixpkgs-unstable {
    inherit system;

    config.allowUnfree = true;
  };

  machineOptions = hostAttrs;
  type = machineOptions.type;
  isServer = type == "server";
  tags = machineOptions.tags or [ ];

  colors = tools.color { };

  machineConfig = machineOptions.config;

  # Lodestar membership, role and location (modules/common/lodestar/): `fleet` in the host file.
  fleet = tools.fleetFrom { inherit name machineOptions; } // {
    inherit repoUrl;
  };

  extraArgs = {
    inherit fleet;
    inherit version;
    currentUser = user;
    currentSystem = system;
    currentSystemName = name;
    currentVersion = version;
    inputs = inputs;

    color = colors;

    type = type;
    tags = tags;
    hardware-profiles = [ ];

    hostPlatform = {
      isLinux = false;
      isDarwin = true;
      isFramework = false;
      isServer = isServer;
    };

    upkgs = upkgs; # Unstable pkgs

    user = user;

    inherit tools;
    umport = builders.umport { lib = upkgs.lib; };
    importCurDir = builders.importCurDir upkgs.lib;
  }
  // extraSpecialArgs;

  systemFunc = inputs.nix-darwin.lib.darwinSystem;

  homeManager =
    (builders.mkHome (
      if machineOptions.options ? home-manager && machineOptions.options.home-manager ? enable then
        machineOptions.options.home-manager.enable
      else
        false
    ) ({ isDarwin = true; } // extraHomeArgs))
      user
      extraArgs;

in
systemFunc {
  inherit system;

  specialArgs = extraArgs;

  modules = [
    { config = machineOptions.options or { }; }
    {
      nixpkgs.overlays = overlays;
      nixpkgs.config.allowUnfree = true;
      nixpkgs.hostPlatform = system;
      system.configurationRevision = inputs.self.rev or inputs.self.dirtyRev or "unknown";
      system.stateVersion = 6;
      system.primaryUser = user.name;
    }

    nixosModules.common

    machineConfig

    inputs.opnix.darwinModules.default
    inputs.lodestar.darwinModules.default
  ]
  ++ extraModules
  ++ [
    homeManager
  ];
}
