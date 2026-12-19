//@ pragma Env XDG_CONFIG_HOME=/nonexistent/cortetsu-launcher-apps-fixture
//@ pragma Env XDG_STATE_HOME=/nonexistent/cortetsu-launcher-apps-state
import QtQuick
import Quickshell
import "modules/launcher/services"
import "services"

// 4.0 F3 I-2: an entry that cannot start says so ("No se pudo abrir X") and
// never becomes a recent one; one that starts is remembered. Only entries
// without a command are launched for real here: no process is spawned.
ShellRoot {
    Timer {
        interval: 10
        running: true
        onTriggered: {
            const fail = msg => { console.error(`APPS_LAUNCH_FAIL ${msg}`); Qt.quit(); };
            Apps.recentIds = [];
            if (Apps.launch({ id: "broken.desktop", name: "Roto", command: [] }) !== false)
                return fail("an entry without a command reported success");
            if (Apps.launch(null) !== false)
                return fail("no entry reported success");
            if (Apps.recentIds.length !== 0)
                return fail(`a failed launch became recent: ${JSON.stringify(Apps.recentIds)}`);
            const toasts = CortetsuToaster.toasts;
            if (toasts.length !== 1 || toasts[0].message !== "No se pudo abrir Roto" || toasts[0].type !== 2)
                return fail(`toast=${JSON.stringify(toasts)}`);
            if (Apps.launchNewWindow({ id: "x.desktop", name: "Sin acciones", command: [] }) !== false)
                return fail("new window of a broken entry reported success");
            Apps.launch({ id: "", name: "", command: [] });
            if (CortetsuToaster.toasts[0].message !== "No se pudo abrir la aplicación")
                return fail(`empty name: ${CortetsuToaster.toasts[0].message}`);
            if (CortetsuToaster.toasts.length !== 3)
                return fail("new window failure was not announced");
            console.log("APPS_LAUNCH_PASS");
            Qt.quit();
        }
    }
}
