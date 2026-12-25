import QtQuick
import Quickshell.Io

// Focusing a window through Hyprland warps the pointer to it. This reads where
// the pointer is, lets the caller focus, and puts it back.
Item {
    id: root

    property var pending: null
    signal ready(var client)

    function run(client: var): void {
        root.pending = client;
        position.exec(["hyprctl", "cursorpos"]);
    }

    Process {
        id: position
        stdout: StdioCollector {
            onStreamFinished: {
                const client = root.pending;
                root.pending = null;
                if (!client)
                    return;
                root.ready(client);
                const match = /^\s*(-?[\d.]+)\s*,\s*(-?[\d.]+)/.exec(this.text);
                if (!match)
                    return;
                back.x = Math.round(Number(match[1]));
                back.y = Math.round(Number(match[2]));
                back.restart();
            }
        }
    }

    Timer {
        id: back
        interval: 12
        property int x: 0
        property int y: 0
        onTriggered: CortetsuHypr.moveCursor(x, y)
    }
}
