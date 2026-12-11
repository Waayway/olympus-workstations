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
  };

  outputs =
    inputs:
    let
      systems = import ./systems.nix { inherit inputs; };
      inherit (inputs.nixpkgs) lib;
    in
    {
      inherit (systems) nixosConfigurations darwinConfigurations;

      # The server's runtime host list for this repo (design doc 4.1): every host of
      # this flake with the agent on, keyed by its agent hostName, with channel/role/
      # location read straight from its host file's `fleet`.
      lodestar.hosts = inputs.lodestar.lib.hostsFrom {
        inherit (inputs.self) nixosConfigurations darwinConfigurations;
        # The tailnet's MagicDNS domain, as in olympus-servers: every member gets a
        # `dnsName` (`<hostName>.<tailnet>`), the Tailscale identity the server matches
        # peers by. Without it the server refuses the whole list ("host X has no
        # Tailscale identity").
        tailnet = "tail41ca60.ts.net";
      };

      # Evaluation check of Haru on hephaestus (tests/haru.nix): the unit exists
      # where the option is on, nothing wants it, it listens on loopback only, and
      # hosts without the option get none of it.
      checks.x86_64-linux.haru = import ./tests/haru.nix {
        pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
        inherit lib;
        inherit (inputs.self) nixosConfigurations;
      };

      # Evaluation check of fw-fanctrl on hermes (tests/fw-fanctrl.nix): the option is
      # declared by our own module, not nixpkgs' IFD-carrying one, the unit renders
      # with our strategies, and hosts without the option get none of it.
      checks.x86_64-linux.fw-fanctrl = import ./tests/fw-fanctrl.nix {
        pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
        inherit lib;
        inherit (inputs.self) nixosConfigurations;
      };

      # Evaluation check of lodestar.hosts (tests/lodestar-hosts.nix): the four real
      # hosts list with the channel/role/location their own host file sets, and a
      # synthetic non-member never appears.
      checks.x86_64-linux.lodestar-hosts = import ./tests/lodestar-hosts.nix {
        pkgs = inputs.nixpkgs.legacyPackages.x86_64-linux;
        inherit lib;
        hostsFrom = inputs.lodestar.lib.hostsFrom;
        inherit (inputs.self) nixosConfigurations darwinConfigurations;
      };
    };
}
