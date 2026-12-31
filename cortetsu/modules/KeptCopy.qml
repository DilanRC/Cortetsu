import QtQml
import Quickshell
import Quickshell.Io

// The last text this generation read or wrote of one of its own files, for
// when an older one writes over it (CarryOver.js). Private: its folder opens
// for its owner only. Without it nothing is recovered and nothing else fails.
QtObject {
    id: root

    required property string name
    readonly property string folder: `${Quickshell.env("XDG_STATE_HOME") || `${Quickshell.env("HOME")}/.local/state`}/cortetsu/compat`
    property var entry: null
    property bool read: false
    property string text: ""

    function recall(): var {
        if (!read) {
            read = true;
            file.reload();
            try {
                const data = JSON.parse(file.text());
                if (data?.schema === 1 && data.data && typeof data.data === "object")
                    entry = data;
            } catch (nothingKept) {}
        }
        return entry?.data ?? null;
    }
    // `raw`: what is on disk now.
    function keep(raw: string): void {
        let data;
        try {
            data = JSON.parse(raw);
        } catch (damaged) {
            return;
        }
        const before = recall();
        if (before && JSON.stringify(before) === JSON.stringify(data))
            return;
        entry = { schema: 1, generation: build.text().trim(), revision: (entry?.revision ?? 0) + 1, data };
        text = JSON.stringify(entry);
        if (before || makeFolder.done)
            file.setText(text);
        else
            makeFolder.running = true;
    }

    readonly property Process makeFolder: Process {
        // startup inventory: cortetsu:compat-folder
        id: makeFolder
        property bool done: false
        command: ["mkdir", "-p", "-m", "700", "--", root.folder]
        onRunningChanged: {
            if (running || done)
                return;
            done = true;
            Qt.callLater(() => root.file.setText(root.text));
        }
    }
    readonly property FileView build: FileView {
        path: `${Quickshell.shellDir}/BUILD_ID`
        preload: false
        blockAllReads: true
        printErrors: false
    }
    readonly property FileView file: FileView {
        path: `${root.folder}/${root.name}.json`
        preload: false
        blockAllReads: true
        printErrors: false
    }
}
