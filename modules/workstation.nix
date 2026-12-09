# Every file under modules/workstation/, as one module (same pattern as
# olympus-lib's modules/common.nix). Passed to mkSystem/mkDarwin's
# `extraModules`; this repo's home-manager modules (`*_home.nix`) come in
# separately through `extraHomeArgs.homeEntry` (modules/home.nix), not here.
{ umport, ... }:
{
  imports = umport {
    paths = [ ./workstation ];
    recursive = true;
    includeHome = false;
  };
}
