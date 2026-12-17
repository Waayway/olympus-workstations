{
  hostPlatform,
  user,
  lib,
  ...
}:
{
  config = lib.optionalAttrs hostPlatform.isDarwin {
    # `brew bundle` upgrades the aerospace cask but leaves the old server running; a stale
    # server stops tracking new windows (Claude, Discord, ... never get tiled) until restarted.
    system.activationScripts.postActivation.text = ''
      if sudo --user=${user.name} -- /opt/homebrew/bin/aerospace --version 2>&1 | grep -q "versions don't match"; then
        echo "restarting AeroSpace (stale server after upgrade)..." >&2
        launchctl asuser "$(id -u -- ${user.name})" sudo --user=${user.name} -- \
          /usr/bin/osascript -e 'quit app "AeroSpace"' || true
        sleep 2
        launchctl asuser "$(id -u -- ${user.name})" sudo --user=${user.name} -- \
          /usr/bin/open -a AeroSpace || true
      fi
    '';
  };
}
