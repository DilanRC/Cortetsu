import QtQuick
import Quickshell
import Quickshell.Io
import "."

// Links data/long-jobs.fish where fish looks for what other programs add, so
// that new terminals tell when a long command ends. shell.qml loads this only
// while the preference is on. The link goes through `current`: after a rollback
// to a generation without the file fish skips it.
Scope {
    id: root
    readonly property string folder: `${Quickshell.env("XDG_DATA_HOME") || `${Quickshell.env("HOME")}/.local/share`}/fish/vendor_conf.d`
    readonly property string link: `${folder}/cortetsu-long-jobs.fish`

    Component.onCompleted: makeFolder.running = true
    // Also runs when the shell leaves, with the preference still on.
    // `-type l`: a file that somebody wrote there is not ours.
    Component.onDestruction: {
        if (CortetsuConfig.longJobSeconds === 0)
            Quickshell.execDetached(["find", root.link, "-maxdepth", "0", "-type", "l", "-delete"]);
    }

    // startup inventory: cortetsu:long-jobs-link
    Process {
        id: makeFolder
        command: ["mkdir", "-p", "--", root.folder]
        onExited: code => { if (code === 0) makeLink.running = true; }
    }
    Process {
        id: makeLink
        // Without -f: the one that is there is already this one, or not ours.
        command: ["ln", "-sT", "--", Quickshell.shellPath("data/long-jobs.fish"), root.link]
    }
}
