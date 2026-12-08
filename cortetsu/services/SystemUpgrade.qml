pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "SystemUpgradeModel.js" as Model

// The native repository upgrade (cortetsu-system-update). The upgrade runs
// as the system unit cortetsu-system-upgrade, outside the shell: closing
// Ajustes or restarting the shell never interrupts pacman. This singleton
// only reads the state the unit publishes and asks polkit to start it.
Singleton {
    id: root

    readonly property string helper: "/usr/local/libexec/cortetsu/cortetsu-system-update"
    readonly property string statusPath: "/run/cortetsu-update/status.json"
    readonly property string policyPath: "/usr/share/polkit-1/actions/org.cortetsu.system-update.policy"

    // Installed by scripts/install-system-updater.sh (root).
    property bool installed: false
    // The last published state, or null (none yet, or unreadable).
    property var status: null
    property real now: Date.now()
    readonly property bool running: !!status && status.state === "running" && !stale
    readonly property bool stale: Model.stale(status, now)
    // "" | starting | running | locked | stale-lock | denied | failed
    property string startState: ""

    // The policy can be installed while the shell runs; a missing file has
    // nothing to watch, so callers re-check when the section is shown.
    function refresh(): void {
        policyFile.reload();
    }

    function start(): void {
        if (!installed || running || starter.running)
            return;
        startState = "starting";
        starter.running = true;
    }

    FileView {
        id: policyFile
        path: root.policyPath
        printErrors: false
        onLoaded: root.installed = true
        onLoadFailed: root.installed = false
    }

    FileView {
        id: statusFile
        path: root.statusPath
        printErrors: false
        watchChanges: true
        // A replaced file is a new inode: reload explicitly.
        onFileChanged: reload()
        onLoaded: {
            const parsed = Model.parse(text());
            if (parsed !== null)
                root.status = parsed;
        }
    }

    // While a run is shown, its age decides whether it is stale; the file
    // watch may miss the directory being created, so it is reloaded too.
    Timer {
        running: root.status?.state === "running" || root.startState === "starting"
        interval: 2000
        repeat: true
        onTriggered: {
            root.now = Date.now();
            statusFile.reload();
        }
    }

    // startup inventory: cortetsu:system-upgrade-start (on request only)
    Process {
        id: starter
        command: ["pkexec", root.helper, "start"]
        stdout: StdioCollector { id: starterOutput }
        onExited: code => {
            let state = "";
            try { state = JSON.parse(starterOutput.text.trim()).state ?? ""; } catch (error) {}
            // pkexec: 126 = authorization refused or dismissed, 127 = not authorized.
            root.startState = state === "started" || state === "running" ? "running"
                : state === "locked" || state === "stale-lock" ? state
                : code === 126 || code === 127 ? "denied"
                : "failed";
            statusFile.reload();
        }
    }
}
