import QtQuick
import Quickshell
import Quickshell.Io
import "../services"
import "."
import "CortetsuFullscreen.js" as Fullscreen

// Keeps the last 30 seconds of a game in memory and writes them only when the
// shortcut asks. shell.qml loads this only while the preference is on. The
// recorder takes the whole monitor, so it runs only while a Steam game fills it
// in sight: with another workspace in front it leaves, and what it had is lost.
Scope {
    id: root

    readonly property string monitor: CortetsuHypr.steamGameWindows.find(game => (game.lastIpcObject?.fullscreen ?? 0) > 1
        && Fullscreen.shownWorkspace(game.monitor, CortetsuHypr.workspaces.values) === game.workspace)?.monitor?.name ?? ""

    onMonitorChanged: {
        // What is in front now is not the game: this does not wait.
        recorder.running = false;
        settle.restart();
    }
    Component.onCompleted: settle.restart()

    CortetsuShortcut {
        name: "replaySave"
        description: "Save the last 30 seconds of the game"
        onPressed: {
            // Without a game in sight it may still be closing: it keeps nothing.
            if (recorder.running && root.monitor !== "")
                recorder.signal(10); // SIGUSR1: write what is kept
            else
                CortetsuToaster.toast(qsTr("Nada que guardar"), qsTr("Los últimos segundos se conservan con un juego de Steam a pantalla completa"), "videocam_off");
        }
    }
    // A game changes its window several times as it opens.
    Timer {
        id: settle
        interval: 1500
        onTriggered: {
            if (root.monitor === "")
                return;
            // The one of the other monitor is still leaving.
            if (recorder.running) {
                settle.restart();
                return;
            }
            recorder.command = ["cortetsu-record", "replay", root.monitor];
            recorder.running = true;
        }
    }
    // startup inventory: cortetsu:game-replay
    Process {
        id: recorder
        // The recorder writes the path of each file it leaves.
        stdout: SplitParser {
            onRead: path => {
                if (path.startsWith("/"))
                    CortetsuToaster.toast(qsTr("Últimos 30 segundos guardados"), path, "videocam");
            }
        }
        // It ends only when asked to. By itself, it is not tried again in this game.
        onExited: code => {
            if (code !== 0 && root.monitor !== "" && !settle.running)
                CortetsuToaster.toast(qsTr("No se guardan los últimos segundos"), qsTr("El grabador se cerró con el código %1").arg(code), "videocam_off", 1);
        }
    }
}
