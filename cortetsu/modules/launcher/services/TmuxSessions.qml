pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../.."
import "../../../services"

// The sessions tmux keeps (">tmux texto"). They are asked for once, when the
// mode is entered, and typing filters them. With no tmux server running the
// list is empty: asking does not start one.
QtObject {
    id: root

    // idle | loading | ready
    property string status: "idle"
    property var all: []
    property var results: []
    property bool active: false

    function prefixFor(): string {
        return `${CortetsuConfig.actionPrefix}tmux `;
    }

    // Called by the launcher on every edit of the search text.
    function update(text: string): void {
        const on = text.startsWith(prefixFor());
        if (on && !root.active && !job.running) {
            root.status = "loading";
            job.running = true;
        }
        root.active = on;
        root.results = on ? root.shape(text.slice(prefixFor().length)) : [];
        root.query = on ? text : "";
    }
    property string query: ""

    function shape(text: string): var {
        const words = text.toLowerCase().split(/\s+/).filter(word => word);
        const matches = root.all.filter(session => words.every(word => `${session.name} ${session.directory}`.toLowerCase().includes(word)));
        return matches.map(session => ({
            id: session.id,
            name: session.name,
            desc: [session.windows === 1 ? qsTr("1 ventana") : qsTr("%1 ventanas").arg(session.windows),
                Projects.shorten(session.directory),
                session.window ? qsTr("Abierta: ir a su terminal") : session.attached ? qsTr("Abierta en otro sitio") : qsTr("Suelta")].join(" · "),
            icon: "terminal",
            dangerous: false,
            onClicked: list => {
                list.screenState.launcher = false;
                root.go(session);
            }
        }));
    }

    // The terminal that already shows it, or a new one.
    function go(session: var): void {
        if (session.window && CortetsuHypr.focusWindow(session.window))
            return;
        CortetsuProcessLauncher.launchPersistent([...CortetsuConfig.terminalCommand, "tmux", "attach-session", "-t", session.id], "", "tmux");
    }

    // startup inventory: cortetsu:launcher-tmux (on query only)
    property Process job: Process {
        command: ["cortetsu-project", "sessions"]
        stdout: StdioCollector { id: output }
        onExited: {
            let read = [];
            try {
                read = JSON.parse(output.text);
            } catch (error) {
                console.warn("cortetsu-project:", error);
            }
            root.all = Array.isArray(read) ? read : [];
            root.status = "ready";
            root.results = root.active ? root.shape(root.query.slice(root.prefixFor().length)) : [];
        }
        // The helper could not start: that is an answer too, not a wait.
        onRunningChanged: if (!running && root.status === "loading") Qt.callLater(() => {
            if (!root.job.running && root.status === "loading")
                root.status = "ready";
        })
    }
}
