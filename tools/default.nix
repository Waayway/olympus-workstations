# Every file in tools/ as an attrset, keyed by file name: `tools/mkAppCategory.nix`
# becomes `tools.mkAppCategory`. Same pattern as olympus-lib/tools/default.nix;
# merged with the lib's own `tools` (color, fleetFrom) in systems.nix so every
# module gets one `tools` specialArg with both.
{ lib }:
lib.mapAttrs'
  (name: _: lib.nameValuePair (lib.removeSuffix ".nix" name) (import (./. + "/${name}")))
  (
    lib.filterAttrs (
      name: type: type == "regular" && lib.hasSuffix ".nix" name && name != "default.nix"
    ) (builtins.readDir ./.)
  )
