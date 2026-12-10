{
  lib,
  color,
  hostPlatform,
  ...
}:
let
  # Tokyo Night Night, from the one palette (tools/color.nix in olympus-lib) that the bar,
  # the terminal and the Hyprland config also use. Hex without '#' there, with it in rasi.
  c = name: "#${color.${name}}";
in
lib.optionalAttrs hostPlatform.isLinux {
  home.file.".config/rofi/theme.rasi".text = ''
    * {
      background:     ${c "bg"};
      background-alt: ${c "bg_highlight"};
      foreground:     ${c "fg"};
      muted:          ${c "comment"};
      accent:         ${c "blue"};
      urgent:         ${c "red"};
      active:         ${c "green"};

      background-color: transparent;
      text-color:       @foreground;
      margin:           0;
      padding:          0;
      spacing:          0;
    }

    window {
      width:            600px;
      background-color: @background;
      border:           2px;
      border-color:     @accent;
      border-radius:    10px;
    }

    mainbox {
      padding:  12px;
      children: [ inputbar, listview ];
      spacing:  10px;
    }

    inputbar {
      padding:          8px 12px;
      spacing:          8px;
      border-radius:    6px;
      background-color: @background-alt;
      children:         [ prompt, entry ];
    }

    prompt {
      text-color: @accent;
    }

    entry {
      placeholder:       "search";
      placeholder-color: @muted;
    }

    listview {
      lines:        8;
      columns:      1;
      fixed-height: false;
      scrollbar:    false;
      spacing:      4px;
    }

    element {
      padding:       8px 12px;
      spacing:       8px;
      border-radius: 6px;
    }

    element normal.normal, element alternate.normal {
      background-color: transparent;
      text-color:       @foreground;
    }

    element normal.urgent, element alternate.urgent {
      text-color: @urgent;
    }

    element normal.active, element alternate.active {
      text-color: @active;
    }

    element selected.normal, element selected.active, element selected.urgent {
      background-color: @background-alt;
      text-color:       @accent;
    }

    element-icon {
      size:           1.2em;
      vertical-align: 0.5;
    }

    element-text {
      text-color:     inherit;
      vertical-align: 0.5;
    }
  '';
}
