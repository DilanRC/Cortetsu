//@ pragma Env XDG_CONFIG_HOME=/nonexistent/cortetsu-launcher-projects-fixture
import QtQuick
import Quickshell
import "modules/launcher/services"

// F5 L-2: the launcher's ">proy" mode reads the recent projects of the
// editors in $HOME (scripts/features/test-cortetsu-launcher-projects.py builds
// that home and a PATH with doubles for the editors and sqlite3 is the real
// one). EXPECT lists the names that must show, in order, for each query.
ShellRoot {
    id: root
    readonly property var expect: JSON.parse(Quickshell.env("PROJECTS_EXPECT") || "{}")
    property var queries: Object.keys(expect)
    property int step: -1

    function fail(msg: string): void { console.error(`LAUNCHER_PROJECTS_FAIL ${msg}`); Qt.quit(); }

    function next(): void {
        root.step += 1;
        if (root.step >= root.queries.length) {
            console.log("LAUNCHER_PROJECTS_PASS");
            Qt.quit();
            return;
        }
        Projects.update(`${Projects.prefixFor()}${root.queries[root.step]}`);
        wait.restart();
    }

    Timer {
        id: wait
        interval: 50
        repeat: true
        property int ticks: 0
        onTriggered: {
            if (Projects.status !== "ready")
                return ++ticks > 160 ? root.fail(`never ready (${Projects.status})`) : undefined;
            const key = root.queries[root.step];
            const got = Projects.results.map(r => r.name);
            if (JSON.stringify(got) !== JSON.stringify(root.expect[key]))
                return root.fail(`query "${key}": ${JSON.stringify(got)} != ${JSON.stringify(root.expect[key])}`);
            ticks = 0;
            stop();
            root.next();
        }
    }

    Timer {
        interval: 10
        running: true
        onTriggered: {
            // Off the mode, nothing is read.
            Projects.update("sin prefijo");
            if (Projects.status !== "idle" || Projects.results.length !== 0)
                return root.fail(`read without the mode: ${Projects.status}`);
            root.next();
        }
    }
}
