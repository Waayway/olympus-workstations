# AGENTS.md

`olympus-workstations`: atlas, apollo (nix-darwin) and hermes, hephaestus
(NixOS) — Thijs's desktop and Mac fleet. Public. Takes `olympus-lib` as a flake
input for the builders, the generic helpers and the common modules every host
gets; this repo adds its own `modules/workstation/` tree, `mkDarwin` and the
workstation-only inputs. Read this before changing anything.

## Machines

| Host | What | System | User |
|---|---|---|---|
| atlas | work MacBook Pro M4 Max, macOS 27 | aarch64-darwin | thijsvanwaaij |
| apollo | personal MacBook Pro M1 Pro | aarch64-darwin | thijsvw |
| hermes | Framework 13 (AMD) | x86_64-linux | waayway |
| hephaestus | desktop (AMD) | x86_64-linux | waayway |

Not managed by this repo: the servers (`olympus-servers`, private), the old
work laptop (`14m2max`).

## Layout

- `flake.nix`: `olympus-lib` as the only input with its own URL; every input
  the lib pins (`nixpkgs`, `nixpkgs-unstable`, `home-manager`, `nixos-hardware`,
  `opnix`, `lodestar`, `nixvim`) behind `inputs.<name>.follows =
  "olympus-lib/<name>"` — one nixpkgs everywhere. This repo's own inputs:
  `nix-darwin`, `nix-homebrew` (+ `brew-src`, pinned to the Homebrew release
  that knows macOS 27), `nix-flatpak`, `companion-modules`. Outputs come from `systems.nix`
  (`nixosConfigurations`, `darwinConfigurations`), `lodestar.hosts` (the server's runtime
  host list for this repo, `lodestar.lib.hostsFrom` over those two), plus
  `checks.haru` (Haru on hephaestus, `tests/haru.nix`) and `checks.lodestar-hosts`
  (`tests/lodestar-hosts.nix`).
- `hosts/workstations/<name>.nix`: one file per machine, same format as before
  the split (`system`, `user`, `type`, `tags`, `channel`, `fleet`, `options`,
  `config`).
- `lib/mkDarwin.nix`: the nix-darwin builder. Rewritten the same way
  `olympus-lib`'s `lib/mkSystem.nix` was: closed over this repo's own
  `nixpkgs`/`tools`/`builders`/`nixosModules` (bound once in `systems.nix`),
  takes `{ inputs, repoUrl, overlays?, extraModules?, extraSpecialArgs?,
  extraHomeArgs? }` and returns `name: hostAttrs: darwinConfiguration`. No
  longer imports a hardcoded `modules/system.nix`; builds its module list from
  `olympus-lib`'s `nixosModules.common` plus `extraModules`
  (`modules/workstation.nix`).
- `tools/mkAppCategory.nix`: builds a `workstation.apps.<name>` module from a
  list of apps (see the doc comment in the file). `tools/default.nix` imports
  it the same by-filename pattern as `olympus-lib`'s own `tools/`;
  `systems.nix` merges this repo's `tools` with `olympus-lib.tools` (`color`,
  `fleetFrom`) into one attrset so every module — this repo's and the lib's —
  gets the same `tools` specialArg either way.
- `modules/workstation.nix`: every file under `modules/workstation/`, as one
  module — passed to `mkSystem`/`mkDarwin` as `extraModules`. `modules/home.nix`
  is the home-manager equivalent (`*_home.nix` files), passed as
  `extraHomeArgs.homeEntry`.
- `modules/workstation/`: `apps darwin desktop development games gaming
  hardware lodestar networking shell storage`. `apps/` is cross-platform
  (`workstation.apps.<category>.enable`, single apps off with
  `workstation.apps.<category>.<app>.enable = false`); `darwin/` is
  Mac-specific (`darwin.*` options); `desktop/` is Hyprland/Quickshell/greetd
  (Linux only); `lodestar/token.nix` sets the one shared
  `lodestar.agent.tokenFile` path every host of this repo uses (see "Lodestar"
  below and `docs/lodestar.md`).
- `wallpapers/`: referenced by `modules/workstation/desktop/wallpapers_home.nix`.
- `pkgs/speech-cpp/`: not in nixpkgs, packaged locally for Haru
  (`modules/workstation/apps/haru.nix`, hephaestus); the overlay lives in
  `systems.nix`.
- `docs/gaming.md`: hephaestus, Steam/Heroic/CachyOS-style tuning.
- `docs/lodestar.md`: the shared token path, where its 1Password item lives,
  and the exact commands to create and place it on a Mac and on Linux.
- `tests/haru.nix`: evaluation check of Haru on hephaestus.
- `tests/lodestar-hosts.nix`: evaluation check of `lodestar.hosts`.

## Rules (restated from `olympus-lib/AGENTS.md`; apply here too)

- **Every module is always imported.** `modules/workstation.nix` imports every
  file under `modules/workstation/` on every host of this repo. Never exclude
  a module per host or platform in the import list. A module switches its own
  config off by condition.
- **The folder must match the condition.** `workstation/` is gated on
  `!isServer`, a workstation-only enable option, or home-manager; a file with
  parts for both platforms is split on `hostPlatform.isLinux`/`isDarwin`.
- **How a module turns itself off:**
  - Platform: `lib.optionalAttrs hostPlatform.isLinux` / `isDarwin` around the
    whole module, not `mkIf` (options that don't exist on the other platform
    error even under `mkIf false`).
  - Anything else: `config = lib.mkIf <cond> { … };`.
  - Feature modules declare `options.<category>.<module>.enable` and wrap
    their config in `lib.mkIf config.<category>.<module>.enable`.
- **macOS-only options are `darwin.*`** (`darwin.debloat`,
  `darwin.thermalforge.enable`, `darwin.homebrew.removeUndeclared`).
- **Host files are thin:** identity, which modules/categories are enabled
  (`options`), and a few per-host values in `config`. No package lists, casks
  or macOS settings in host files; shared modules are the defaults.
- **Never merge attrsets with `//` when both sides can share a top-level key**
  (`users`, `home`, `nix`, `networking`, …): `//` is shallow and silently drops
  the left side. Use `lib.mkMerge`.
- **SSH:** these hosts run no sshd; reach the Linux ones through Tailscale SSH
  (`workstation/networking/tailscale.nix`).
- **Formatting:** RFC-style nixfmt from this repo's nixpkgs:
  `$(nix build --no-link --print-out-paths --inputs-from . nixpkgs#nixfmt)/bin/nixfmt <files>`.
- **No git worktrees.** Work in the checkout.
- Commit messages: conventional style (`fix(scope): …`, `feat(workstation): …`),
  no `Co-Authored-By` or other AI attribution trailer.
- Ask before pushing unless the user said to push.

## Branches and pushing

- `unstable`: work lands here; these workstations follow it. `stable` also
  exists (promoted from `unstable`, same as `olympus-servers`), though nothing
  here currently tracks it directly — Lodestar's channel is still
  `unstable` for every host in this table.
- Repo: `https://github.com/Waayway/olympus-workstations` (public; anonymous
  fetch).
- The active `gh` account may lack push rights. Push with the `Waayway` token:
  ```sh
  git -c credential.helper= -c 'credential.helper=!f(){ echo username=Waayway; echo "password=$(gh auth token -u Waayway)"; }; f' push origin HEAD:unstable
  ```

## Verifying changes

New files must be `git add`ed before the flake can see them.

```sh
nix eval .#nixosConfigurations.hermes.config.system.build.toplevel.drvPath
nix eval .#nixosConfigurations.hephaestus.config.system.build.toplevel.drvPath
nix eval .#darwinConfigurations.apollo.config.system.stateVersion
# atlas: evaluate .config, not .system.drvPath or anything that forces
# home-manager.users.thijsvanwaaij.programs.git -- known pre-existing conflict
# (git_home.nix's default email vs. the host file's override), unrelated to
# this repo; see Gotchas.
nix eval .#darwinConfigurations.atlas.config.homebrew.enable
nix eval --json .#lodestar.hosts
nix flake check --no-build --keep-going
```

`services.lodestar-agent.tokenFile` needs the new Lodestar's agent module (the pinned
one doesn't declare it): until the lead bumps the `lodestar` input, evaluating any host
of this repo plainly fails on "the option `services.lodestar-agent.tokenFile' does not
exist" — override `--override-input lodestar git+file://...?rev=<new Lodestar main>`
(and `olympus-lib`'s own `lodestar` input the same way) to check this repo's own changes
meanwhile.

- Derivation hashes change with every commit (`system.configurationRevision`
  embeds the git revision), so compare options, not `drvPath`s, to show a
  change doesn't affect a host.
- This Mac (atlas) has no Linux builder; build Linux things on
  `nixos-manager` (in `olympus-servers`). Darwin builds run locally:
  `nix build .#darwinConfigurations.atlas.system --no-link`.

## Gotchas

- **Hyprland and Quickshell configs are plain files, live-linked.**
  `~/.config/hypr` → `modules/workstation/desktop/hyprland/config/` (Lua +
  hypridle/hyprlock/hyprpaper `.conf`), `~/.config/quickshell` →
  `modules/workstation/desktop/quickshell/config/` (QML bar + notifications),
  via `mkOutOfStoreSymlink`. Edit, then `hyprctl reload` / Quickshell reloads
  itself; no switch. Check Lua with
  `Hyprland --verify-config -c ~/.config/hypr/hyprland.lua` and
  `hyprctl configerrors`. Colours: `tools/color.nix` (Tokyo Night Night, from
  `olympus-lib`) → `~/.config/theme/colors.{lua,conf,json}`
  (`desktop/theme_home.nix`). Monitors and the "primary" monitor:
  `hyprland/config/lua/monitors.lua` + `monitor_policy.lua`.
- **nix-darwin activation order:** system settings → Homebrew →
  post-activation → home-manager. If Homebrew fails, home-manager never runs.
  ThermalForge compiles from source and needs the full Xcode app. Writing
  `com.apple.universalaccess` needs Full Disk Access for the terminal.
- **Shell on atlas:** zsh (no word-splitting of `$VAR`; use arrays), GNU `sed`
  (`sed -i` without `''`).
- **atlas fails today evaluating its home-manager git settings**, a
  pre-existing conflict (not introduced by this repo, confirmed identical on
  the old `nixos-config`): `modules/workstation/shell/git_home.nix` sets
  `programs.git.settings.user.email` as the fleet default, and atlas's own
  host file overrides it to `thijs@vriend.studio` with a plain assignment
  instead of `lib.mkForce`/`lib.mkDefault`, so the module system sees two
  conflicting definitions at the same priority. Harmless as long as nothing
  forces that option path (`.config.system.stateVersion` and similar narrow
  evals are fine); fix by changing the host file's override to
  `lib.mkForce "thijs@vriend.studio"`.
- **The rofi theme is generated**, not an input: `desktop/hyprland/rofi_home.nix` writes `~/.config/rofi/theme.rasi` from the Tokyo Night palette (`tools/color.nix` in `olympus-lib`). The old input (`Murzchnvok/rofi-collection`) is gone upstream, and nixpkgs ships no Tokyo Night rofi theme. Check a change with `rofi -theme <file> -dump-theme` (a broken theme prints "Failed to parse theme").
- **`tidaluna` was dropped.** It had no reference anywhere in
  `modules/workstation/apps/media.nix` or elsewhere in the old `nixos-config`
  — confirmed dead by grep, not carried into this repo's inputs.

## Lodestar (fleet manager)

Every host in the table above has `fleet.member = true` in its host file, so
`modules/common/lodestar/agent.nix` (from `olympus-lib`) turns on
`services.lodestar-agent`. Its `repoUrl` is this repo's own:
`https://github.com/Waayway/olympus-workstations` (passed to
`mkSystem`/`mkDarwin` in `systems.nix`), so every agent on these four hosts
fetches from here, not from `olympus-servers` or the old `nixos-config`.

Its `tokenFile` (`olympus-lib`'s own `lodestar.agent.tokenFile` option, required of
every fleet member) is the one path every host of this repo shares,
`/var/lib/lodestar-agent/token`, set by `modules/workstation/lodestar/token.nix` (not
per host file — none of these hosts has a secrets module to vary it by). The owner
places the actual file by hand, per machine; see `docs/lodestar.md` for the exact
commands and where its 1Password item lives.

`flake.nix` also exports `lodestar.hosts` (`lodestar.lib.hostsFrom` over this repo's
own `nixosConfigurations`/`darwinConfigurations`): the server's runtime list of these
four hosts when `services.lodestar-server.repos.workstations.hostsFromFlake = true`
points at this repo. `tests/lodestar-hosts.nix` (`checks.lodestar-hosts`) checks it
lists exactly these four with the channel/role/location their own host files set.
