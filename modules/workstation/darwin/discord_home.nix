{
  config,
  lib,
  hostPlatform,
  ...
}:
let
  bin = "${config.home.homeDirectory}/.local/libexec/discord-register";
in
lib.optionalAttrs hostPlatform.isDarwin {
  # The `discord` cask's /Applications/Discord.app is a launcher that exec()s the real,
  # self-updating app in place. LaunchServices then loses the process' pid (NSWorkspace lists
  # Discord with pid -1) and AeroSpace, which finds apps by pid, never tiles its window.
  # discord-register.swift waits for a Discord launch and, when the app ended up unregistered,
  # reopens the real bundle through LaunchServices once. Compiled here with the Xcode command
  # line tools (same dependency as finder_sidebar_home.nix) and kept running as a user agent.
  home.activation.discordRegister = lib.hm.dag.entryAfter [ "writeBoundary" ] ''
    if /usr/bin/xcode-select -p >/dev/null 2>&1; then
      run mkdir -p ${lib.escapeShellArg (builtins.dirOf bin)}
      if run /usr/bin/swiftc -O -o ${lib.escapeShellArg bin}.new ${./discord-register.swift} 2>/dev/null; then
        run mv ${lib.escapeShellArg bin}.new ${lib.escapeShellArg bin}
        run /bin/launchctl kickstart -k "gui/$(id -u)/org.nix-community.home.discord-register" 2>/dev/null || true
      else
        echo "discordRegister: swiftc failed, keeping the previous helper" >&2
      fi
    else
      echo "discordRegister: Xcode command line tools missing, skipping" >&2
    fi
  '';

  launchd.agents.discord-register = {
    enable = true;
    config = {
      ProgramArguments = [ bin ];
      RunAtLoad = true;
      KeepAlive = true;
      ThrottleInterval = 30;
      ProcessType = "Background";
    };
  };
}
