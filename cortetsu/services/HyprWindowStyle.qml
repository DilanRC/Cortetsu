pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "../modules"

// Hyprland reads the window look, the private applications, the touchpad and the motion settings from
// preferences.json when it loads its config (hyprland.lua). Once a write
// that changed them is on disk, this asks Hyprland to read the config again.
// Lives with the shell so a change made by a context or a theme switch is
// applied even when Settings is closed.
Singleton {
    id: root

    // idle | applying | applied | failed
    property string state: "idle"
    property string error: ""
    // What Hyprland last read. At start it read the same file the shell did.
    property string applied: ""
    property bool queued: false

    readonly property string wanted: JSON.stringify({
        windows: CortetsuConfig.windows,
        privateApps: CortetsuConfig.privateApps,
        gestures: CortetsuConfig.gestures,
        touchpad: CortetsuConfig.touchpad,
        motionScale: CortetsuConfig.motionScale,
        reducedMotion: CortetsuConfig.reducedMotion
    })

    function apply(): void {
        if (reload.running) {
            root.queued = true;
            return;
        }
        root.queued = false;
        root.state = "applying";
        root.error = "";
        reload.target = root.wanted;
        reload.running = true;
    }

    Connections {
        target: CortetsuConfig
        function onLoadedChanged(): void {
            if (CortetsuConfig.loaded && root.applied === "")
                root.applied = root.wanted;
        }
        function onStored(): void {
            if (root.wanted !== root.applied)
                root.apply();
        }
    }

    // A change made in the shell is applied once its write lands (onStored).
    // One that arrives already on disk (a profile import loads the file the
    // native helper wrote) has no write to wait for, so it is applied now.
    onWantedChanged: Qt.callLater(root.settle)
    function settle(): void {
        const writing = CortetsuConfig.saveState === "pending" || CortetsuConfig.saveState === "saving";
        if (CortetsuConfig.loaded && root.applied !== "" && !writing && root.wanted !== root.applied)
            root.apply();
    }

    Component.onCompleted: if (CortetsuConfig.loaded) root.applied = root.wanted

    Process {
        id: reload
        property string target: ""
        command: ["hyprctl", "reload", "config-only"]
        stdout: StdioCollector { id: out }
        onExited: code => {
            const reply = out.text.trim();
            if (code === 0 && reply === "ok") {
                root.applied = reload.target;
                root.state = "applied";
            } else {
                root.state = "failed";
                root.error = reply || qsTr("hyprctl terminó con código %1").arg(code);
            }
            if (root.queued || root.wanted !== root.applied && root.state !== "failed")
                root.apply();
        }
    }
}
