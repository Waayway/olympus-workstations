# The Lodestar agent's token file (olympus-lib's `lodestar.agent.tokenFile`, required of
# every fleet member): one shared path for every host of this repo, on Mac and on Linux
# alike, since none of them has a secrets module (opnix here only manages the Mac
# signing key, not a token). The owner places the file by hand; see docs/lodestar.md.
_: {
  lodestar.agent.tokenFile = "/var/lib/lodestar-agent/token";
}
