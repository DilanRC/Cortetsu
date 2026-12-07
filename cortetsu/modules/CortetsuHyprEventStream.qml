import QtQuick
import Quickshell.Io
import "CortetsuHyprEventPolicy.js" as HyprEventPolicy

// Cortetsu's own reader of Hyprland's event socket (UMB-02). Quickshell
// connects once and never reconnects; while `active`, this reader connects,
// reconnects with backoff and bumps `epoch` on every new connection so the
// owner can resnapshot. It only reads: no request ever goes through it.
QtObject {
    id: root

    property string path: ""
    property bool active: false
    // Incremented on every established connection; 0 = never connected.
    property int epoch: 0
    readonly property bool connected: stream.connected
    readonly property bool retrying: retry.running
    property int _attempts: 0

    signal event(string name, string data)
    signal resynced()

    function schedule(): void {
        if (!root.active || root.path === "" || retry.running)
            return;
        retry.interval = root._attempts === 0 ? 1 : Math.min(30000, 250 * Math.pow(2, Math.min(root._attempts, 7)));
        root._attempts++;
        retry.restart();
    }

    onActiveChanged: {
        if (active) {
            _attempts = 0;
            schedule();
        } else {
            retry.stop();
            stable.stop();
            if (stream.connected)
                stream.connected = false;
        }
    }
    onPathChanged: if (active && !stream.connected) schedule()
    Component.onCompleted: if (active) schedule()

    // Backoff resets only after a connection has stayed up: a compositor
    // that accepts and closes at once cannot spin resnapshots.
    property Timer stable: Timer {
        interval: 30000
        onTriggered: root._attempts = 0
    }

    property Timer retry: Timer {
        onTriggered: {
            if (root.active && !stream.connected)
                stream.connected = true;
        }
    }

    // Quickshell 0.3.2 crashes if a Socket's own handlers set
    // connected = false: they only schedule a retry.
    property Socket socket: Socket {
        id: stream
        path: root.path
        connected: false
        onConnectedChanged: {
            if (connected) {
                root.epoch++;
                stable.restart();
                root.resynced();
            } else {
                stable.stop();
                root.schedule();
            }
        }
        onError: _ => root.schedule()
        parser: SplitParser {
            onRead: line => {
                const parsed = HyprEventPolicy.parseEventLine(line);
                if (parsed)
                    root.event(parsed.name, parsed.data);
            }
        }
    }
}
