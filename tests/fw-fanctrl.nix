# Evaluation check of fw-fanctrl on hermes (modules/workstation/hardware/fw-fanctrl.nix):
# the option is declared by our own module, not nixpkgs' upstream
# nixos/modules/hardware/fw-fanctrl.nix (that module reads the package's default
# config.json with builtins.readFile at eval time -- an import-from-derivation
# Lodestar's builder, run with --option allow-import-from-derivation false, rejects),
# the unit renders with our strategies, and non-Framework hosts get none of it. Only
# nixosConfigurations is iterated, like tests/lodestar-hosts.nix -- darwinConfigurations.atlas has
# its own unrelated, pre-existing eval landmine (see AGENTS.md) that a plain `or false`
# probe over every host would otherwise trip.
{
  pkgs,
  lib,
  nixosConfigurations,
}:
let
  hermes = nixosConfigurations.hermes.config;
  declarations = nixosConfigurations.hermes.options.hardware.fw-fanctrl.enable.declarations;
  withFan = lib.filterAttrs (_: c: c.config.hardware.fw-fanctrl.enable or false) nixosConfigurations;
  withoutFan = lib.filterAttrs (
    _: c: !(c.config.hardware.fw-fanctrl.enable or false)
  ) nixosConfigurations;
in
# The option exists only where we declare it now -- nixpkgs' own module (an IFD) must
# never be part of the evaluated module set, or disabledModules regressed.
assert lib.all (decl: !(lib.hasSuffix "nixos/modules/hardware/fw-fanctrl.nix" decl)) declarations;
assert lib.any (decl: lib.hasSuffix "workstation/hardware/fw-fanctrl.nix" decl) declarations;
# Somebody turns it on (hermes), or this check proves nothing about the others.
assert withFan != { };
assert lib.hasAttr "hermes" withFan;
assert hermes.systemd.services.fw-fanctrl.serviceConfig.Type == "simple";
assert hermes.systemd.services.fw-fanctrl.serviceConfig.Restart == "always";
assert lib.hasInfix "/bin/fw-fanctrl " hermes.systemd.services.fw-fanctrl.serviceConfig.ExecStart;
assert lib.hasInfix "--config" hermes.systemd.services.fw-fanctrl.serviceConfig.ExecStart;
assert lib.hasInfix "/bin/ectool " hermes.systemd.services.fw-fanctrl.serviceConfig.ExecStopPost;
assert lib.elem hermes.hardware.fw-fanctrl.package hermes.environment.systemPackages;
assert lib.elem hermes.hardware.fw-fanctrl.ectoolPackage hermes.environment.systemPackages;
# framework.nix's own strategy values come through the merge untouched.
assert hermes.hardware.fw-fanctrl.config.defaultStrategy == "cool";
assert hermes.hardware.fw-fanctrl.config.strategyOnDischarging == "cool";
assert hermes.hardware.fw-fanctrl.config.strategies.cool.fanSpeedUpdateFrequency == 2;
# The failing twin: every other NixOS host (hephaestus has no `fw-fanctrl` option
# definitions of its own) must come out with the service off, not just undeclared.
assert withoutFan != { };
assert lib.all (c: !(c.config.hardware.fw-fanctrl.enable or false)) (lib.attrValues withoutFan);
assert lib.all (c: !(lib.hasAttr "fw-fanctrl" c.config.systemd.services)) (
  lib.attrValues withoutFan
);
pkgs.runCommand "fw-fanctrl" { } "touch $out"
