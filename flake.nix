{
  description = "olympus-workstations: atlas, apollo, hermes, hephaestus — Thijs's desktop and Mac fleet";

  inputs = {
    olympus-lib.url = "github:Waayway/olympus-lib/unstable";

    # Every input olympus-lib pins: one nixpkgs (and one of each) everywhere.
    nixpkgs.follows = "olympus-lib/nixpkgs";
    nixpkgs-unstable.follows = "olympus-lib/nixpkgs-unstable";
    home-manager.follows = "olympus-lib/home-manager";
    nixos-hardware.follows = "olympus-lib/nixos-hardware";
    opnix.follows = "olympus-lib/opnix";
    lodestar.follows = "olympus-lib/lodestar";
    nixvim.follows = "olympus-lib/nixvim";

    nix-darwin = {
      url = "github:nix-darwin/nix-darwin/nix-darwin-26.05";
      inputs.nixpkgs.follows = "olympus-lib/nixpkgs";
    };

    nix-homebrew = {
      url = "github:zhaofengli/nix-homebrew";
      # Pin brew ourselves: 7.0.8 is the first release here that knows macOS 27
      # (golden_gate), needed for atlas. (Older brew can also crash parsing the
      # current cask API.)
      inputs.brew-src = {
        url = "github:Homebrew/brew/7.0.8";
        flake = false;
      };
    };

    nix-flatpak.url = "github:gmodena/nix-flatpak";

    # Companion modules for the Stream Deck (mangohud, linux-media); their flake
    # builds the folder streamdeck.nix hands to Companion. `nix flake update
    # companion-modules`.
    companion-modules = {
      url = "github:Waayway/companion-modules";
      inputs.nixpkgs.follows = "olympus-lib/nixpkgs";
    };

    # github:Murzchnvok/rofi-collection 404s at HEAD (checked 2026-12-09, gone or
    # renamed upstream); pinned to the exact revision the old nixos-config's
    # flake.lock already had, which is still fetchable by rev. Needs a real fix
    # (fork or replacement) before this repo goes public.
    rofiThemeRepo = {
      url = "github:Murzchnvok/rofi-collection?rev=f1f063f00403a292581375aff51981b4d14850b2";
      flake = false;
    };
  };

  outputs =
    inputs:
    let
      systems = import ./systems.nix { inherit inputs; };
      inherit (inputs.nixpkgs) lib;
    in
    {
      inherit (systems) nixosConfigurations darwinConfigurations;

      # Evaluation check of Haru on hephaestus (tests/haru.nix): the unit exists
      # where the option is on, nothing wants it, it listens on loopback only, and
      # hosts without the option get none of it.
      checks.x86_64-linux.haru = import ./tests/haru.nix {
        pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
        inherit lib;
        inherit (inputs.self) nixosConfigurations;
      };
    };
}
