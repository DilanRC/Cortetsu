pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Hyprland
import Quickshell.Io
import Quickshell.Wayland
import "../../components/misc"
import ".."

Scope {
    id: root
    property alias lock: sessionLock
    readonly property bool lockReady: sessionLock.locked

    function requestLock(): void {
        sessionLock.locked = true;
    }

    WlSessionLock {
        id: sessionLock
        LockSurface { lock: sessionLock; pam: pam; keyboard: keyboard }
    }

    Pam { id: pam; lock: sessionLock }

    // The keyboard's layout and lock keys, read once for every monitor's
    // surface and only while the session is locked.
    QtObject {
        id: keyboard
        property string layout: ""
        property bool capsLock: false
        property bool numLock: false
        property bool again: false

        // Asked for by events, never by a clock: the lock starts, a key goes
        // down (a lock key or a layout switch is a key), Hyprland reports a
        // new layout, or the outputs come back from DPMS.
        function refresh(): void {
            if (!sessionLock.locked)
                return;
            // A read already under way may predate this change: run again when it ends.
            if (keyboardProbe.running)
                keyboard.again = true;
            else
                keyboardProbe.running = true;
        }
        // The compositor applies the key before the answer is worth reading.
        function keyPressed(): void {
            keyDebounce.restart();
        }

        function update(raw: string): void {
            try {
                const keyboards = JSON.parse(raw)?.keyboards ?? [];
                const main = keyboards.find(device => device.main) || keyboards[0];
                if (!main)
                    return;
                layout = String(main.active_keymap ?? main.activeKeymap ?? "").trim();
                capsLock = Boolean(main.capsLock ?? main.caps_lock ?? false);
                numLock = Boolean(main.numLock ?? main.num_lock ?? false);
            } catch (_) {
                layout = "";
                capsLock = false;
                numLock = false;
            }
        }
    }

    // startup inventory: cortetsu:lock-keyboard-probe (on demand, while locked)
    Process {
        id: keyboardProbe
        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: keyboard.update(text)
        }
        onExited: if (keyboard.again) {
            keyboard.again = false;
            keyboard.refresh();
        }
    }

    Timer {
        id: keyDebounce
        interval: 150
        onTriggered: keyboard.refresh()
    }

    Connections {
        target: sessionLock
        function onLockedChanged(): void {
            if (sessionLock.locked)
                keyboard.refresh();
        }
    }

    Connections {
        target: Hyprland
        function onRawEvent(event): void {
            if (event.name === "activelayout" && !CortetsuHypr.idleDpmsOff)
                keyboard.refresh();
        }
    }

    Connections {
        target: CortetsuHypr
        function onIdleDpmsOffChanged(): void {
            if (!CortetsuHypr.idleDpmsOff)
                keyboard.refresh();
        }
    }

    CustomShortcut { name: "lock"; description: "Lock the current session"; onPressed: sessionLock.locked = true }

    IpcHandler {
        target: "lock"
        function lock(): void { root.requestLock() }
        function isLocked(): bool { return sessionLock.locked }
    }
}
