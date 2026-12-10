# Evaluation check of `lodestar.hosts` (flake.nix, `lodestar.lib.hostsFrom` over this
# repo's own nixosConfigurations/darwinConfigurations): the four real hosts show up with
# the channel, role and location their own host file sets under `fleet`, and a host that
# is not a fleet member (the agent off) never appears in the output -- proven with a
# failing twin (a synthetic config, not a real host file) fed into the same `hostsFrom`
# alongside the real ones.
{
  pkgs,
  lib,
  nixosConfigurations,
  darwinConfigurations,
  hostsFrom,
}:
let
  hosts = hostsFrom { inherit nixosConfigurations darwinConfigurations; };

  expected = {
    hermes.channel = "unstable";
    hermes.role = "workstation";
    hermes.location = "home";
    hephaestus.channel = "unstable";
    hephaestus.role = "workstation";
    hephaestus.location = "home";
    apollo.channel = "unstable";
    apollo.role = "workstation";
    apollo.location = "home";
    atlas.channel = "unstable";
    atlas.role = "workstation";
    atlas.location = "home";
  };

  matchesExpected = lib.all (
    name:
    hosts.${name}.channel == expected.${name}.channel
    && hosts.${name}.role == expected.${name}.role
    && hosts.${name}.location == expected.${name}.location
  ) (builtins.attrNames expected);

  # The failing twin: not a real host file, a fleet member in nothing but name --
  # `services.lodestar-agent.enable = false`, which is what every host gets when its
  # `fleet.member` is false (olympus-lib's modules/common/lodestar/agent.nix). hostsFrom
  # must drop it before it ever reads `hostName`/`role`/`location`.
  notAMember = {
    config.services.lodestar-agent = {
      enable = false;
      hostName = "not-a-member";
      channel = "unstable";
      user = "nobody";
      role = null;
      location = null;
      tailscale = { };
    };
    pkgs.stdenv.hostPlatform.system = "x86_64-linux";
  };

  twinHosts = hostsFrom {
    nixosConfigurations = nixosConfigurations // {
      "not-a-member" = notAMember;
    };
    inherit darwinConfigurations;
  };
in
assert builtins.attrNames hosts == builtins.attrNames expected;
assert matchesExpected;
assert !(twinHosts ? "not-a-member");
assert builtins.attrNames twinHosts == builtins.attrNames hosts;
pkgs.runCommand "lodestar-hosts" { } "touch $out"
