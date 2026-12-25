pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import "."
import "CortetsuToplevels.js" as CortetsuToplevels

// Which sessions of Claude Code or Codex wait for their user. Their own hooks
// say it, each in a file of one folder (`cortetsu-waiting`); here the folder is
// watched (inotify, nothing runs meanwhile). Nothing exists with none connected.
Singleton {
    id: root

    readonly property bool enabled: CortetsuConfig.waitingAgents.length > 0
    property var sessions: []
    // On an empty workspace Quickshell still gives the last window: `activated`
    // comes from the compositor and says whether it is really in front.
    readonly property string focusedAddress: CortetsuHypr.focusedToplevel?.wayland?.activated
        ? CortetsuHypr.focusedToplevel.lastIpcObject?.address ?? "" : ""
    // One whose window was closed waits for nobody. Outside a window (tmux, a
    // remote connection) there is nothing to go to, but it is still told.
    readonly property var waiting: root.sessions.filter(session => !session.window
        || CortetsuToplevels.isLive(CortetsuHypr.liveAddresses, session.window))
    // Where a press goes: those that cannot go on without an answer come first.
    readonly property var next: root.waiting.find(session => session.window) ?? null
    // For the Hub: null, or what it shows of all of them.
    readonly property var summary: root.waiting.length === 0 ? null : ({
        asks: root.waiting[0].kind === "asks",
        label: root.waiting.length === 1 ? root.waiting[0].project || root.waiting[0].agent
            : qsTr("%1 esperan").arg(root.waiting.length),
        tooltip: root.waiting.slice(0, 6).map(root.describe).concat(root.next ? qsTr("Pulsa para ir") : []).join("\n")
    })

    function describe(session: var): string {
        const what = session.kind === "asks" ? qsTr("%1 necesita tu respuesta") : qsTr("%1 ha terminado");
        return [what.arg(session.agent), session.project, Qt.formatTime(new Date(session.since * 1000), CortetsuRegional.clockPattern)]
            .filter(part => part).join(" · ");
    }

    function go(): void {
        const next = root.next;
        if (next && CortetsuHypr.focusWindow(next.window))
            root.seen(next);
    }

    function seeFocused(): void {
        root.sessions.filter(session => session.window && session.window === root.focusedAddress).forEach(root.seen);
    }

    function seen(session: var): void {
        root.sessions = root.sessions.filter(other => other.id !== session.id);
        Quickshell.execDetached(["cortetsu-waiting", "seen", session.id]);
    }

    function receive(text: string): void {
        try {
            const read = JSON.parse(text);
            root.sessions = Array.isArray(read) ? read : [];
            // Its window may have come in front while the list was read.
            root.seeFocused();
        } catch (error) {
            console.warn("cortetsu-waiting:", error);
        }
    }

    onFocusedAddressChanged: root.seeFocused()
    onEnabledChanged: if (!root.enabled) root.sessions = []

    LazyLoader {
        active: root.enabled

        Scope {
            id: watcher
            property bool listed: false
            Component.onCompleted: list.running = true

            FileView {
                // The first list makes the folder, that has to exist to be watched.
                path: watcher.listed ? `${Quickshell.env("XDG_RUNTIME_DIR")}/cortetsu/waiting` : ""
                preload: false
                printErrors: false
                watchChanges: true
                onFileChanged: settle.restart()
            }
            Timer {
                id: settle
                interval: 60
                onTriggered: {
                    if (list.running)
                        settle.restart();
                    else
                        list.running = true;
                }
            }
            // startup inventory: cortetsu:waiting-agents
            Process {
                id: list
                command: ["cortetsu-waiting", "list"]
                stdout: StdioCollector { onStreamFinished: if (root.enabled) root.receive(text) }
                onExited: {
                    // Again once watched: what arrived in between was not seen.
                    if (!watcher.listed) {
                        watcher.listed = true;
                        settle.restart();
                    }
                }
            }
        }
    }
}
