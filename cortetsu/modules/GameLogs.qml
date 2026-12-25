import QtQuick
import Quickshell
import Quickshell.Io
import "../services"
import "."

// How each game went, from the log MangoHud keeps of it. shell.qml loads this
// only while the preference is on: it asks MangoHud for a log per game and
// watches their folder (inotify). `cortetsu-hardware-probe --games collect`
// starts with a game, waits for its end, gives the notice and leaves.
Scope {
    id: root

    readonly property list<string> helper: ["cortetsu-hardware-probe", "--games"]

    // Asked for while it was already looking.
    property bool again: false

    Component.onCompleted: connect.running = true
    // Also runs when the shell leaves, with the preference still on.
    Component.onDestruction: {
        if (!CortetsuConfig.gameSummary)
            Quickshell.execDetached([...root.helper, "disconnect"]);
    }

    // startup inventory: cortetsu:game-logs
    Process {
        id: connect
        command: [...root.helper, "connect"]
        stdout: StdioCollector { id: answer }
        // A game can have ended while the shell was away.
        onExited: code => {
            if (code !== 0)
                return;
            // Theirs, if MangoHud.conf already had one.
            folder.path = JSON.parse(answer.text).folder;
            settle.restart();
        }
    }
    FileView {
        id: folder
        preload: false
        printErrors: false
        watchChanges: true
        onFileChanged: settle.restart()
    }
    Timer {
        id: settle
        interval: 200
        onTriggered: {
            root.again = collect.running;
            collect.running = true;
        }
    }
    // Goes with the preference, also in the middle of a game. If the shell
    // leaves before the game does, the next one asks again.
    Process {
        id: collect
        command: [...root.helper, "collect"]
        onExited: {
            if (root.again)
                settle.restart();
        }
    }
}
