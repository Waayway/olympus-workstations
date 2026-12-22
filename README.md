# olympus-workstations

Thijs's desktop and Mac fleet — part of the `olympus-*` split of
[Waayway/nixos-config](https://github.com/Waayway/nixos-config):

- `olympus-lib` — the builders, generic helpers and common modules (flake
  input of this repo)
- `olympus-workstations` (this repo) — atlas, apollo (nix-darwin), hermes,
  hephaestus (NixOS)
- `olympus-servers` — the homelab and hosting fleet (private)

See `AGENTS.md` for the machine table, the module layout and the rules.

## History

Filtered from `Waayway/nixos-config` (`git filter-repo`, 2026-12-09) to only
the paths that make up this repo (`hosts/workstations/`,
`modules/workstation/`, `wallpapers/`, `lib/mkDarwin.nix`,
`tools/mkAppCategory.nix`, `docs/gaming.md`,
`pkgs/speech-cpp/`, `tests/haru.nix`; both since removed), so `git blame` on anything here still points at the real
commit that wrote it. The full, unfiltered history (every host, every commit,
including the servers) stays at `Waayway/nixos-config`.
