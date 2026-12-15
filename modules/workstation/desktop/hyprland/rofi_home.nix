{
  lib,
  color,
  hostPlatform,
  ...
}:
# The rofi launcher theme (Super+Space and the bar's launcher button start
# `rofi -show drun -theme ~/.config/rofi/theme.rasi`). It used to come from
# Murzchnvok/rofi-collection (tokyonight), which is gone from GitHub; this is the same
# layout with the colours from tools/color.nix.
lib.optionalAttrs hostPlatform.isLinux {
  home.file.".config/rofi/theme.rasi".text = ''
    configuration {
      font: "JetBrainsMono Nerd Font 10";

      drun {
        display-name: "";
      }

      run {
        display-name: "";
      }

      window {
        display-name: "";
      }

      timeout {
        delay: 10;
        action: "kb-cancel";
      }
    }

    * {
      border: 0;
      margin: 0;
      padding: 0;
      spacing: 0;

      bg: #${color.bg};
      bg-alt: #${color.bg_highlight};
      fg: #${color.dark5};
      fg-alt: #${color.fg_dark};

      background-color: @bg;
      text-color: @fg;
    }

    window {
      transparency: "real";
      width: 700px;
    }

    mainbox {
      children: [inputbar, listview];
    }

    inputbar {
      background-color: @bg-alt;
      children: [prompt, entry];
    }

    entry {
      background-color: inherit;
      padding: 12px 3px;
    }

    prompt {
      background-color: inherit;
      padding: 12px;
    }

    listview {
      lines: 8;
    }

    element {
      children: [element-icon, element-text];
    }

    element-icon {
      padding: 10px 10px;
      size: 20px;
    }

    element-text {
      padding: 10px 0;
    }

    element-text selected {
      text-color: @fg-alt;
    }
  '';
}
