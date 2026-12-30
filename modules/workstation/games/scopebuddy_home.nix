{
  lib,
  pkgs,
  osConfig ? null,
  hostPlatform,
  ...
}:
# ScopeBuddy's defaults, ~/.config/scopebuddy/scb.conf (a bash file ScopeBuddy sources).
# Only that file is managed: ScopeBuddy writes its other config files (noscope.conf,
# gamemode.conf, AppID/*.conf for per-game overrides) into the same folder.
#
# SCB_AUTO_RES, SCB_AUTO_HDR and SCB_AUTO_VRR make ScopeBuddy read the monitor's current
# resolution, HDR and VRR state and pass the matching gamescope flags. On a wlroots-style
# compositor (Hyprland) ScopeBuddy has no notion of a primary monitor and aborts the launch
# with "Primary display not supported" unless gamescope is given `-O <connector>`, so that
# one flag is still needed. It is not hardcoded: hyprland/config/lua/monitor_policy.lua
# publishes the primary monitor's connector in $XDG_RUNTIME_DIR/hypr/primary-monitor, which
# is also where the gaming workspace (and so the gamescope window) lives.
#
# If that file is missing (no Hyprland, or no monitor yet) the auto variables are switched
# off and gamescope starts plain, rather than the game failing to launch.
#
# VRR: SCB_AUTO_VRR asks wlr-randr whether adaptive sync is on *at launch*, but Hyprland
# runs the monitors with vrr = 2 (only while something is fullscreen, games.lua), so at
# launch it reads off and gamescope never gets --adaptive-sync. It is passed always
# instead: gamescope then asks for VRR and Hyprland grants it once the window is
# fullscreen; on a monitor without VRR the flag does nothing.
#
# gamemode: the conf is sourced after scopebuddy has put Steam's %command% in $command, so
# the conf can prefix it with gamemoderun (programs.gamemode, games/tuning.nix). Launch
# options stay `scb -- %command%`.
#
# HDR: SCB_AUTO_HDR reads the desktop's HDR state, which on Hyprland is a stub (1.5.0) and
# would be off anyway (the desktop stays SDR). So HDR follows the monitor instead:
# monitor_policy.lua writes primary-monitor-hdr (1 for monitors with `hdr = true` in
# monitors.lua) and then gamescope gets --hdr-enabled and DXVK/VKD3D get DXVK_HDR=1, so
# games offer their HDR option. Hyprland switches the monitor to HDR while the fullscreen
# gamescope asks for it (render.cm_auto_hdr). `SCB_HDR=0 scb -- %command%` turns it off
# for one game. No vk-hdr-layer or ENABLE_HDR_WSI: Mesa has it built in, and the layer
# breaks gamescope.
#
# Mouse: --force-grab-cursor keeps gamescope in relative mouse mode all the time, instead of
# switching with the game's cursor visibility (which drops or jumps the cursor in some games).
#
# Per-game arguments: AppID/<steam appid>.conf is sourced after scb.conf, so it can append
# to $command. The ones below are managed; other AppID files are left to ScopeBuddy.
# ~/.config/scopebuddy/local.conf, if it exists, is sourced at the end of scb.conf and is
# not managed: a place to try settings without a rebuild.
lib.optionalAttrs hostPlatform.isLinux {
  config = lib.mkIf (osConfig != null && (osConfig.programs.games.enable or false)) {
    xdg.configFile."scopebuddy/scb.conf".text = ''
      # Managed by NixOS (modules/workstation/games/scopebuddy_home.nix). Per-game
      # settings go in ~/.config/scopebuddy/AppID/<steam appid>.conf, which is sourced after
      # this file.

      hypr="''${XDG_RUNTIME_DIR:-/run/user/$(id -u)}/hypr"
      primary="$(cat "$hypr/primary-monitor" 2>/dev/null || true)"
      hdr="$(cat "$hypr/primary-monitor-hdr" 2>/dev/null || echo 0)"
      # Nadare's games run SDR (it sets DXVK_HDR=0 itself), so the monitor stays SDR too.
      case "$command" in
        *io.github.frostlinuxdev.Nadare*) hdr=0 ;;
      esac
      hdr="''${SCB_HDR:-$hdr}"

      if [ -n "$primary" ]; then
        SCB_AUTO_RES=1
        SCB_AUTO_HDR=1
        SCB_AUTO_VRR=0
        SCB_GAMESCOPE_ARGS="--mangoapp -f --force-grab-cursor -O $primary --adaptive-sync"
        if [ "$hdr" = 1 ]; then
          SCB_GAMESCOPE_ARGS="$SCB_GAMESCOPE_ARGS --hdr-enabled"
          export DXVK_HDR=1
        fi
      else
        SCB_AUTO_RES=0
        SCB_AUTO_HDR=0
        SCB_AUTO_VRR=0
        SCB_GAMESCOPE_ARGS="--mangoapp -f --force-grab-cursor"
      fi

      # gamemode for every game; it wraps the game inside gamescope, not gamescope itself.
      if command -v gamemoderun >/dev/null; then
        command="gamemoderun $command"
      fi

      # OptiScaler, installed per game with OptiTux (games/modding.nix): OptiTux copies it
      # next to the game's exe under a DLL name the game loads (dxgi.dll unless picked
      # otherwise) and records that name in optiscaler_manifest.json. Wine still loads its
      # own builtin DLL of that name, so the native one is preferred here for any .exe in
      # the command that has a manifest beside it. AppID confs that change the exe call
      # this again. Uninstalling in OptiTux removes the manifest, and with it the override.
      scb_optiscaler() {
        local arg dir dll
        eval "set -- $command"
        for arg in "$@"; do
          case "$arg" in *.exe | *.EXE) ;; *) continue ;; esac
          dir="''${arg%/*}"
          [ -f "$dir/optiscaler_manifest.json" ] || continue
          dll="$(sed -n 's/.*"injection_dll": *"\([^"]*\)\.dll".*/\1/p' "$dir/optiscaler_manifest.json")"
          [ -n "$dll" ] || continue
          case ";$WINEDLLOVERRIDES;" in *";$dll=n,b;"*) continue ;; esac
          export WINEDLLOVERRIDES="''${WINEDLLOVERRIDES:+$WINEDLLOVERRIDES;}$dll=n,b"
        done
      }
      scb_optiscaler

      # Nadare (games/nadare.nix) from a Steam shortcut: without Steam's overlay in LD_PRELOAD.
      # Nadare passes it on to the host's flatpak, which starts the game's container; outside
      # Steam's FHS environment the overlay finds no libGL.so.1 and flatpak dies on it ("error
      # while loading shared libraries"). The Steam overlay does not work in these games.
      case "$command" in
        *io.github.frostlinuxdev.Nadare*) SCB_NESTEDFIX=0 ;;
      esac

      # Unmanaged, for trying things without a rebuild (PROTON_LOG=1, extra flags).
      if [ -f "$HOME/.config/scopebuddy/local.conf" ]; then
        . "$HOME/.config/scopebuddy/local.conf"
      fi
    '';

    # Baldur's Gate 3: straight into the game without the Larian launcher or gamemode, with the load order
    # written just before (Limo's own BG3 deployer writes an outdated modsettings.lsx). The Script
    # Extender is bin/DWrite.dll (deployed by Limo, games/modding.nix); Wine has its own
    # DWrite, so the native one has to be preferred or the extender never loads.
    xdg.configFile."scopebuddy/AppID/1086940.conf".text = ''
      # Managed by NixOS (modules/workstation/games/scopebuddy_home.nix).
      export WINEDLLOVERRIDES="''${WINEDLLOVERRIDES:+$WINEDLLOVERRIDES;}DWrite=n,b"
      # No gamemode: it pins games to the X3D cache cores (12 of 24 CPUs), and Wine then
      # rejects the all-CPU affinity mask Wwise sets on its audio threads. Wwise drops the
      # thread it already started, so the game either crashes ~3 s in or runs without sound.
      command="''${command#gamemoderun }"
      # Start bin/bg3_dx11.exe (DirectX 11; bg3.exe is Vulkan) directly: the Larian
      # launcher (.NET) crashes under Proton, and when it goes down before the game has
      # detached, gamescope takes the game with it. DirectX 11 rather than Vulkan for
      # OptiScaler, whose Vulkan support is the weakest.
      command="''${command//Launcher\/LariLauncher.exe/bin\/bg3_dx11.exe}"
      scb_optiscaler
      # Load order: write modsettings.lsx from the mods Limo deployed (games/modding.nix).
      if [ -f "$HOME/limo/bg3-loadorder.py" ]; then
        ${pkgs.python3}/bin/python3 "$HOME/limo/bg3-loadorder.py" write \
          >"$HOME/limo/bg3-loadorder.log" 2>&1 || true
      fi
    '';
  };
}
