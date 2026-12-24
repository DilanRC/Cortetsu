pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "../modules"
import "SystemUpgradeModel.js" as Model

// The native upgrade (cortetsu-system-update). It runs as the system unit
// cortetsu-system-upgrade, outside the shell: closing Ajustes or restarting
// the shell never interrupts pacman. This singleton reads the state the
// unit publishes, asks polkit to start it (one password, typed in
// Cortetsu's agent) and to cancel it. `all` adds the AUR, built by yay as
// the user, and Flatpak to the same run and the same authorization.
Singleton {
    id: root

    readonly property string helper: "/usr/local/libexec/cortetsu/cortetsu-system-update"
    readonly property string statusPath: "/run/cortetsu-update/status.json"

    // The root copy of the helper and its polkit policy are this build's.
    // When not, starting installs them first, in the same authorization.
    property bool ready: false
    property bool installed: false
    // The user's copy of the helper (setup-state reports its own path):
    // what `pkexec … install` copies into place.
    property string selfPath: ""
    // The last published state, or null (none yet, or unreadable).
    property var status: null
    property real now: Date.now()
    readonly property bool running: !!status && status.state === "running" && !stale
    readonly property bool stale: Model.stale(status, now)
    readonly property bool cancellable: running && status.cancellable && !cancelling
    readonly property bool cancelling: canceller.running || (running && status.cancelling)
    // "" | starting | running | locked | stale-lock | denied | failed
    property string startState: ""
    // A start asked for while setup-state was still answering: "all",
    // "repo" or "". It runs once the answer is in, never on a stale guess.
    property string pendingStart: ""

    // The helper can be installed while the shell runs: re-checked when the
    // section is shown and after every start.
    property bool asked: false
    function refresh(): void {
        asked = true;
        if (!setup.running)
            setup.running = true;
    }

    function start(all: bool): void {
        if (running || starter.running)
            return;
        // From the Integrations Center: Ajustes has not asked yet.
        if (!asked)
            refresh();
        if (setup.running) {
            pendingStart = all ? "all" : "repo";
            startState = "starting";
            return;
        }
        const command = ready ? ["pkexec", helper, all ? "start-all" : "start"]
            : selfPath !== "" ? ["pkexec", selfPath, "install", all ? "all" : "repo"]
            : [];
        // The AUR is an integration: while it is off its step never starts.
        if (all && command.length > 0 && !CortetsuConfig.integrationEnabled("INT-DEV-05"))
            command.push("no-aur");
        if (command.length === 0) {
            startState = "failed";
            return;
        }
        startState = "starting";
        starter.command = command;
        starter.running = true;
    }

    function cancel(): void {
        if (cancellable && !canceller.running)
            canceller.running = true;
    }

    // startup inventory: cortetsu:system-upgrade-setup (on request only)
    Process {
        id: setup
        command: ["cortetsu-system-update", "setup-state"]
        stdout: StdioCollector { id: setupOutput }
        onExited: code => {
            let data = null;
            try { data = JSON.parse(setupOutput.text.trim()); } catch (error) {}
            root.ready = code === 0 && data?.ready === true;
            root.installed = code === 0 && data?.installed === true;
            root.selfPath = typeof data?.self === "string" && data.self.startsWith("/") ? data.self : "";
            if (root.pendingStart !== "") {
                const all = root.pendingStart === "all";
                root.pendingStart = "";
                root.startState = "";
                root.start(all);
            }
        }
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
        interval: 1000
        repeat: true
        onTriggered: {
            root.now = Date.now();
            statusFile.reload();
        }
    }

    // startup inventory: cortetsu:system-upgrade-start (on request only)
    Process {
        id: starter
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
            root.refresh();
        }
    }

    // startup inventory: cortetsu:system-upgrade-cancel (on request only)
    Process {
        id: canceller
        command: ["pkexec", root.helper, "cancel"]
        onExited: statusFile.reload()
    }
}
