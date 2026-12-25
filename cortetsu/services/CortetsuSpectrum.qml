pragma Singleton

import QtQml
import Quickshell
import Quickshell.Io
import "../modules"

// Optional first-party spectrum boundary. The shell remains usable when cava
// is absent; consumers receive a stable zero-filled list instead of an
// upstream service object.
//
// cava reads the configuration written here, never the user's
// ~/.config/cava/config: the parser below needs raw ASCII output with ';'
// between bars, and cava's default is an ncurses display.
QtObject {
    id: root

    readonly property int barCount: CortetsuConfig.visualiserBars
    property list<real> values: Array(barCount).fill(0)
    property bool available: false
    property int consumers: 0
    property int retries: 0
    property bool resting: false
    // cava runs while a spectrum is on screen and for nobody else: a
    // visualiser hidden by the windows over it holds no count.
    readonly property bool shouldRun: consumers > 0
    // The configuration file for the current bar count is on disk.
    property bool configReady: false
    readonly property string configPath: `${Quickshell.env("XDG_RUNTIME_DIR") || "/tmp"}/cortetsu-cava.conf`
    readonly property string config: [
        "[general]", `bars = ${barCount}`, "framerate = 30",
        // Three seconds of silence and it stops reading until there is sound.
        "sleep_timer = 3",
        "[input]", "method = pulse",
        // Bass first, treble last; stereo would mirror both halves.
        "[output]", "channels = mono", "mono_option = average", "method = raw", "raw_target = /dev/stdout", "data_format = ascii",
        "ascii_max_range = 100", "bar_delimiter = 59", "frame_delimiter = 10", ""
    ].join("\n")

    function writeConfig(): void {
        root.configReady = false;
        if (!root.shouldRun)
            return;
        // FileView emits no saved for identical text (cava's file from the
        // last run); that file is already the one cava needs.
        if (configFile.text() === root.config)
            root.configReady = true;
        else
            configFile.setText(root.config);
    }

    onShouldRunChanged: {
        root.retries = 0;
        root.resting = false;
        if (!shouldRun) {
            root.configReady = false;
            root.available = false;
            root.values = Array(root.barCount).fill(0);
        } else {
            root.writeConfig();
        }
    }
    // A new bar count restarts cava with a matching file.
    onConfigChanged: {
        retries = 0;
        resting = false;
        if (shouldRun)
            writeConfig();
    }
    Component.onCompleted: if (shouldRun) writeConfig()

    function consume(line: string): void {
        const parsed = line.trim().split(";")
            .map(value => Number(value))
            .filter(value => Number.isFinite(value));
        if (parsed.length === 0)
            return;
        const next = parsed.slice(0, barCount).map(value => Math.max(0, Math.min(1, value / 100)));
        while (next.length < barCount)
            next.push(0);
        available = true;
        retries = 0;
        // Silence after silence changes nothing on screen.
        if (next.some(value => value > 0) || values.some(value => value > 0))
            values = next;
    }

    property FileView configFile: FileView {
        path: root.configPath
        printErrors: false
        onSaved: root.configReady = true
        onSaveFailed: root.configReady = false
    }

    // startup inventory: cortetsu:spectrum (conditional on cava availability)
    property Process cavaProcess: Process {
        // Without cava the process fails to start once and running turns false.
        command: ["cava", "-p", root.configPath]
        readonly property bool wanted: root.shouldRun && root.configReady && !root.resting
        // An exit asked for here is not a failure, even if by the time it
        // arrives somebody wants the spectrum again.
        property bool stopping: false
        onWantedChanged: if (!wanted) stopping = running
        running: wanted
        onRunningChanged: if (!running) {
            root.available = false;
            root.values = Array(root.barCount).fill(0);
        }
        // The audio server restarted under it: again after a rest, a few times.
        onExited: {
            if (!stopping && wanted)
                root.resting = true;
            stopping = false;
        }
        stdout: SplitParser {
            splitMarker: "\n"
            onRead: data => root.consume(data)
        }
    }

    property Timer rest: Timer {
        interval: 2000 * Math.pow(2, root.retries)
        running: root.resting && root.retries < 5
        onTriggered: {
            root.retries++;
            root.resting = false;
        }
    }
}
