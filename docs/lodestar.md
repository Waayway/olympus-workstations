# Lodestar on these four machines

Every host in this repo (`AGENTS.md`'s machine table) has `fleet.member = true` in its
host file, so `services.lodestar-agent` is on (`olympus-lib`'s
`modules/common/lodestar/agent.nix`). Its `repoUrl` is this repo's own
(`https://github.com/Waayway/olympus-workstations`, `systems.nix`), and its `tokenFile`
is the one path every host of this repo shares (`modules/workstation/lodestar/token.nix`):

```
/var/lib/lodestar-agent/token
```

None of these hosts has a secrets module for provisioning it (opnix here only manages
the Mac code-signing key, not a token — see `olympus-lib/AGENTS.md`'s Lodestar section).
The owner places the file by hand, once per machine.

## Where the token lives

One 1Password item per host, vault **Homelab**:

```
op://Homelab/lodestar-agent-<host>/credential
```

(`<host>` is `hermes`, `hephaestus`, `apollo` or `atlas`.) The server's matching copy, in
`services.lodestar-server.agentTokenFiles.<host>` on `nixos-manager`, is not this repo's
concern — see `olympus-servers`.

## Creating and placing the token

Generate it **once**, off any of these hosts, with a CSPRNG (never by hand, never typed):

```sh
openssl rand -hex 32
```

Save the result as the 1Password item above, then never show it again except to paste
it straight into the command below.

**On Linux** (hermes, hephaestus), as root:

```sh
sudo sh -c 'umask 077; cat > /var/lib/lodestar-agent/token'
```

**On a Mac** (apollo, atlas), the same command, also as root:

```sh
sudo sh -c 'umask 077; cat > /var/lib/lodestar-agent/token'
```

Paste the token from the 1Password item, then press Ctrl-D. `umask 077` makes the file
mode `0600`, owned by root (the account `sudo sh` runs as) — what the agent module
requires (an absolute path outside the Nix store; see the assertion in
`olympus-lib`'s `modules/common/lodestar/agent.nix` and the Lodestar agent module's own
check). Do not `cat` the file back to a terminal or log afterwards.

## Rotating or revoking

Same as `docs/operations.md`'s "Agent tokens" → "Rotation" in the Lodestar repo: append
the new token as a second line of this file (the agent accepts every line), update the
1Password item and the server's copy, confirm the host shows "on" again, then remove the
old line.
