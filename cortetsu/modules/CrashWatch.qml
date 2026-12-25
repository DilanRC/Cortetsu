import QtQuick
import Quickshell
import Quickshell.Io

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
        // Apart from the shell, that can leave before the trace arrives.
        onTriggered: Quickshell.execDetached(["cortetsu-crash", "notice"])
    }
}
