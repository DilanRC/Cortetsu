import QtQuick
import Quickshell
import "../services"
import "."

// Tells the user's scripts what changed: `cortetsu-hook` runs the ones of
// ~/.config/cortetsu/hooks/EVENT.d in a scope of their own and leaves, so a slow
// one is nothing to the shell. shell.qml loads this only while the preference is
// on. The end of a long command comes from data/long-jobs.fish.
Scope {
    id: root

    readonly property var palette: CortetsuColours.currentColours
    // Each event with what its scripts get. An empty object is not known yet.
    readonly property var now: ({
        context: CortetsuContexts.loaded ? { context: CortetsuContexts.activeId || "normal" } : {},
        theme: palette.primary ? { theme: CortetsuConfig.themeId, scheme: CortetsuColours.scheme,
            mode: CortetsuColours.currentLight ? "light" : "dark", primary: String(palette.primary) } : {},
        monitors: Quickshell.screens.length > 0 ? { monitors: Quickshell.screens.map(screen => screen.name).sort().join(",") } : {}
    })
    // The last of each that was told. The first is only where it starts.
    property var told: ({})
    property bool upgrading: false

    function tell(event: string, values: var): void {
        CortetsuProcessLauncher.launchPersistent(["cortetsu-hook", "run", event,
            ...Object.entries(values).map(([key, value]) => `${key}=${value}`)], "", "");
    }

    onNowChanged: settle.restart()
    // startup inventory: cortetsu:hooks
    Component.onCompleted: {
        Quickshell.execDetached(["cortetsu-hook", "prepare"]);
        settle.restart();
    }

    // A theme or a dock changes in several steps; a script wants the last one.
    // startup inventory: cortetsu:hooks
    Timer {
        id: settle
        interval: 1500
        onTriggered: {
            for (const [event, values] of Object.entries(root.now)) {
                const said = JSON.stringify(values);
                if (said === "{}" || root.told[event] === said)
                    continue;
                if (root.told[event] !== undefined)
                    root.tell(event, values);
                root.told[event] = said;
            }
        }
    }
    Connections {
        target: SystemUpgrade
        function onRunningChanged(): void {
            if (SystemUpgrade.running)
                root.upgrading = true;
            else if (root.upgrading && SystemUpgrade.status?.state !== "running") {
                root.upgrading = false;
                root.tell("update", { result: SystemUpgrade.status?.state ?? "failed" });
            }
        }
    }
}
