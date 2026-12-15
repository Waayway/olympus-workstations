pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// HDR monitors and their tweaks. Hyprland's monitor policy
// (hyprland/config/lua/monitor_policy.lua) writes the connected `hdr = true`
// monitors to $XDG_RUNTIME_DIR/hypr/hdr-monitors.json; changes go back through
// its monitor_tweak() (`hyprctl dispatch`), which applies and keeps them.
Singleton {
    id: root

    // Monitor names (monitors.lua). Only reassigned when the set changes, so a
    // Repeater over it keeps its delegates while values move.
    property var names: []
    // name -> { output, cm, sdrbrightness, sdrsaturation }
    property var values: ({})

    property var pending: ({})

    function set(name, key, value) {
        // Show the new value right away.
        const all = Object.assign({}, root.values);
        all[name] = Object.assign({}, all[name] ?? {});
        all[name][key] = value;
        root.values = all;

        const p = Object.assign({}, root.pending);
        p[name + "/" + key] = {
            name,
            key,
            value
        };
        root.pending = p;
        if (!send.running)
            send.start();
        settle.restart();
    }

    function setHdr(name, on) {
        set(name, "cm", on ? "hdr" : "srgb");
    }

    // Slider drags call set() on every mouse move: send at most every 60 ms.
    Timer {
        id: send
        interval: 60
        onTriggered: {
            const items = Object.values(root.pending);
            root.pending = {};
            for (const t of items) {
                const v = typeof t.value === "string" ? JSON.stringify(t.value) : Number(t.value).toFixed(2);
                Quickshell.execDetached(["hyprctl", "-q", "dispatch", `monitor_tweak(${JSON.stringify(t.name)}, ${JSON.stringify(t.key)}, ${v})`]);
            }
        }
    }

    // While dragging, the file lags behind the slider; don't let it pull the
    // slider back. Read it again once things are quiet.
    Timer {
        id: settle
        interval: 500
        onTriggered: file.reload()
    }

    FileView {
        id: file
        path: Quickshell.env("XDG_RUNTIME_DIR") + "/hypr/hdr-monitors.json"
        printErrors: false
        watchChanges: true
        onFileChanged: reload()
        onLoaded: {
            if (settle.running)
                return;
            let list = [];
            try {
                list = JSON.parse(text());
            } catch (e) {}
            const vals = {};
            for (const m of list)
                vals[m.name] = m;
            root.values = vals;
            const names = list.map(m => m.name);
            if (names.join("\n") !== root.names.join("\n"))
                root.names = names;
        }
    }
}
