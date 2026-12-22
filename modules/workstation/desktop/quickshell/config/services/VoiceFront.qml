pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io

// The voice-front systemd units on this machine (modules/workstation/apps/voice-front.nix):
// the speech shim (Discord voice speech for iris) and the speech-to-speech Realtime
// server. `available` stays false where the units don't exist, so the menu hides the
// card on every other machine. Starting and stopping goes through systemctl; a polkit
// rule in the same module lets the desktop user do that without a password.
Singleton {
    id: root

    readonly property string realtimeUnit: "voice-front-realtime.service"
    readonly property string shimUnit: "voice-front-shim.service"

    // Whether either unit is installed; checked once so the poll below doesn't run
    // (and log) on machines without them.
    property bool available: false
    // systemd ActiveState per unit: active, activating, deactivating, inactive, failed
    property string realtime: "inactive"
    property string shim: "inactive"
    readonly property bool realtimeInstalled: root.installed.includes(root.realtimeUnit)
    readonly property bool shimInstalled: root.installed.includes(root.shimUnit)
    property var installed: []

    function isOn(state: string): bool {
        return state === "active" || state === "activating";
    }

    function set(unit: string, on: bool) {
        Quickshell.execDetached(["systemctl", on ? "start" : "stop", "--no-block", unit]);
        refresh.restart();
    }

    function toggleRealtime() {
        root.set(root.realtimeUnit, !root.isOn(root.realtime));
    }

    function toggleShim() {
        root.set(root.shimUnit, !root.isOn(root.shim));
    }

    // Is anything installed at all?
    Process {
        running: true
        command: ["systemctl", "list-unit-files", "--no-legend", "--plain", root.realtimeUnit, root.shimUnit]
        stdout: StdioCollector {
            onStreamFinished: {
                root.installed = text.split("\n").map(l => l.trim().split(/\s+/)[0]).filter(u => u.endsWith(".service"));
                root.available = root.installed.length > 0;
            }
        }
    }

    // One `systemctl show` for both units: "Id=…\nActiveState=…" blocks, blank line between.
    Process {
        id: poll
        command: ["systemctl", "show", "--property=Id,ActiveState", root.realtimeUnit, root.shimUnit]
        stdout: StdioCollector {
            onStreamFinished: {
                for (const block of text.split("\n\n")) {
                    const kv = {};
                    for (const line of block.split("\n")) {
                        const i = line.indexOf("=");
                        if (i > 0)
                            kv[line.slice(0, i)] = line.slice(i + 1);
                    }
                    if (kv.Id === root.realtimeUnit)
                        root.realtime = kv.ActiveState ?? "inactive";
                    else if (kv.Id === root.shimUnit)
                        root.shim = kv.ActiveState ?? "inactive";
                }
            }
        }
    }

    Timer {
        interval: 3000
        running: root.available
        repeat: true
        triggeredOnStart: true
        onTriggered: if (!poll.running)
            poll.running = true
    }

    // Right after a click, look again soon instead of waiting for the next tick.
    Timer {
        id: refresh
        interval: 400
        onTriggered: if (!poll.running)
            poll.running = true
    }
}
