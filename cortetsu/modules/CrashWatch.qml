import QtQuick
import Quickshell
import Quickshell.Io
import "../services"

// Tells that a program closed by itself. It watches the folder where systemd
// leaves the dumps (inotify, nothing runs meanwhile); `cortetsu-crash` says
// which ones are new and gives the notice. shell.qml loads this only while the
// preference is on.
Scope {
    // What fell can be the shell itself, that is back by now.
    Component.onCompleted: settle.start()

    FileView {
        path: Quickshell.env("CORTETSU_COREDUMP_DIR") || "/var/lib/systemd/coredump"
        preload: false
        printErrors: false
        watchChanges: true
        onFileChanged: settle.restart()
    }
    // startup inventory: cortetsu:crash-notice
    Timer {
        id: settle
        interval: 200
        // In its own scope: the shell can leave before the trace arrives.
        onTriggered: CortetsuProcessLauncher.launchPersistent(["cortetsu-crash", "notice"], "", "")
    }
}
