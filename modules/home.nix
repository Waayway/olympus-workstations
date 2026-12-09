# The home-manager equivalent of modules/workstation.nix: every *_home.nix file
# under modules/workstation/. Passed as mkSystem/mkDarwin's
# `extraHomeArgs.homeEntry` (olympus-lib's mkHome default only covers its own
# empty modules/common/, see olympus-lib/AGENTS.md).
{ umport, ... }:
{
  imports = umport {
    paths = [ ./workstation ];
    recursive = true;
    includeHome = true;
  };
}
