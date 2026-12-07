//@ pragma Env XDG_CONFIG_HOME=/nonexistent/cortetsu-hypr-event-stream-fixture
import QtQuick
import Quickshell
import Quickshell.Io
import "modules"

// Plan 4.0, noctalia/umbriel-companion::UMB-02. Plays Hyprland's .socket2
// against CortetsuHyprEventStream: it waits for a socket that does not exist
// yet, connects with epoch 1, delivers parsed events and drops malformed
// lines, reconnects with epoch 2 after the compositor side closes, and
// disconnects for good when deactivated. Never touches the real compositor.
ShellRoot {
    id: fixture

    property var events: []
    property int resyncs: 0
    property int connections: 0
    property var current: null
    property int step: 0
    property int ticks: 0
    readonly property string socketPath: `${Quickshell.env("XDG_RUNTIME_DIR")}/cortetsu-hypr-events-fixture-${Quickshell.processId}.sock`

    function fail(message: string): void {
        console.error(`HYPR_EVENT_STREAM_FAIL step=${fixture.step} ${message}`);
        Qt.quit();
    }

    CortetsuHyprEventStream {
        id: stream
        path: fixture.socketPath
        active: true
        onEvent: (name, data) => fixture.events = fixture.events.concat([`${name}|${data}`])
        onResynced: fixture.resyncs++
    }

    SocketServer {
        id: server
        active: false
        path: fixture.socketPath
        handler: Socket {
            id: client
            Component.onCompleted: {
                fixture.connections++;
                fixture.current = client;
            }
        }
    }

    Timer {
        interval: 25
        repeat: true
        running: true
        onTriggered: {
            if (++fixture.ticks > 400)
                return fixture.fail(`timeout events=${fixture.events} epoch=${stream.epoch}`);
            switch (fixture.step) {
            case 0:
                // No socket yet: the reader keeps retrying without an epoch.
                if (fixture.ticks < 8)
                    return;
                if (stream.connected || stream.epoch !== 0 || !stream.retrying)
                    return fixture.fail(`premature connected=${stream.connected} retrying=${stream.retrying}`);
                server.active = true;
                fixture.step = 1;
                break;
            case 1:
                if (!stream.connected || !fixture.current?.connected)
                    return;
                if (stream.epoch !== 1 || fixture.resyncs !== 1)
                    return fixture.fail(`epoch=${stream.epoch} resyncs=${fixture.resyncs}`);
                fixture.current.write("workspace>>2\nnot an event\n>>x\nBAD>>y\nopenwindow>>a,1,kitty,t>>t\n");
                fixture.current.flush();
                fixture.step = 2;
                break;
            case 2:
                if (fixture.events.length < 2)
                    return;
                if (fixture.events.join(";") !== "workspace|2;openwindow|a,1,kitty,t>>t")
                    return fixture.fail(`events=${fixture.events.join(";")}`);
                fixture.current.connected = false;
                fixture.step = 3;
                break;
            case 3:
                if (fixture.connections < 2 || !stream.connected)
                    return;
                if (stream.epoch !== 2 || fixture.resyncs !== 2)
                    return fixture.fail(`epoch=${stream.epoch} resyncs=${fixture.resyncs}`);
                stream.active = false;
                fixture.step = 4;
                break;
            case 4:
                if (stream.connected || stream.retrying)
                    return fixture.fail("still connected after deactivation");
                console.log("HYPR_EVENT_STREAM_PASS");
                Qt.quit();
            }
        }
    }
}
