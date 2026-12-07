//@ pragma Env XDG_CONFIG_HOME=/nonexistent/cortetsu-launcher-files-fixture
import QtQuick
import Quickshell
import "modules/launcher/services"

// Plan 4.0, noctalia/translator::TR-01/TR-03: the launcher's file mode shows
// exactly one of help, loading, error or result, and never presents the hits
// of a query the user already left as hits of the new one. The settle timer
// is stopped before plocate could run: no index is read.
ShellRoot {
    Timer {
        interval: 10
        running: true
        onTriggered: {
            const fail = msg => { console.error(`LAUNCHER_FILES_FAIL ${msg}`); Qt.quit(); };
            const p = Files.prefixFor();
            Files.update(`${p}ab`);
            Files.settle.stop();
            if (Files.status !== "searching") return fail(`loading=${Files.status}`);
            Files.results = [{ id: "/old", name: "old-hit" }];
            Files.status = "ready";
            Files.update(`${p}abc`);
            Files.settle.stop();
            if (Files.status !== "searching") return fail(`requery=${Files.status}`);
            if (Files.results.length !== 0) return fail("stale hits shown while searching a new query");
            Files.results = [{ id: "/old", name: "old-hit" }];
            Files.update(`${p}a`);
            if (Files.status !== "idle" || Files.results.length !== 0) return fail(`help=${Files.status}`);
            console.log("LAUNCHER_FILES_PASS");
            Qt.quit();
        }
    }
}
