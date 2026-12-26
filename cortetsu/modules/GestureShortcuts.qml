pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import "../components/misc"
import "../services"
import "launcher/services"
import "CortetsuHyprActions.js" as HyprActions
import "Gestures.js" as Gestures

// The touchpad gestures the shell carries out (hyprland/gestures.lua sends
// them as global shortcuts). One finger too many must not close a window
// behind the lock, so with the session locked none of them does anything.
Scope {
    id: root

    required property var lockController

    function ipc(...args): void {
        Quickshell.execDetached(["cortetsu", "shell", "ipc", ...args]);
    }

    function run(action: string): bool {
        if (root.lockController.lock.locked)
            return false;
        const [kind, name] = [action.split(":")[0], action.slice(action.indexOf(":") + 1)];
        switch (kind) {
        case "surface":
            if (name === "launcher") {
                if (CortetsuHypr.focusedFullscreen)
                    return false;
                CortetsuShellState.toggleLauncher(null);
                return true;
            }
            // By its own shortcut: the same as its keys, with their own rules.
            return CortetsuHypr.dispatchAction(HyprActions.shellShortcut(name));
        case "window":
            // Nothing in front: Hyprland would answer with an error.
            const address = CortetsuHypr.activeToplevel?.address;
            if (!address)
                return false;
            return CortetsuHypr.dispatchAction(name === "close" ? HyprActions.closeWindow(address)
                : name === "float" ? HyprActions.toggleFloat(address)
                : HyprActions.toggleFullscreen(address, name === "maximize" ? "maximized" : "fullscreen"));
        case "media":
            if (name === "playPause")
                Players.active?.togglePlaying();
            else if (name === "next")
                Players.active?.next();
            else
                Players.active?.previous();
            return true;
        case "capture":
            root.ipc("picker", name === "record" ? "record" : "open");
            return true;
        case "dnd":
            CortetsuNotifications.toggleDnd();
            return true;
        case "lock":
            root.lockController.requestLock();
            return true;
        case "app":
            return Apps.launch(DesktopEntries.byId(name));
        }
        return false;
    }

    Variants {
        model: Gestures.active(CortetsuConfig.gestures).filter(gesture => !gesture.native).map(gesture => gesture.key)

        CustomShortcut {
            required property string modelData
            name: `gesture-${modelData.replace(":", "-")}`
            description: qsTr("Gesto del touchpad")
            // Read when it fires: a new action needs no new shortcut.
            onPressed: root.run(Gestures.action(CortetsuConfig.gestures, modelData))
        }
    }
}
