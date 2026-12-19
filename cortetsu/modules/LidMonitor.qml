import QtQuick
import QtCore
import Quickshell
import Quickshell.Io
import "../services"

// Lid closed with an external monitor. logind keeps the machine awake there
// (HandleLidSwitchDocked=ignore) but the internal panel stays an active
// output: its workspace holds the focus behind a closed lid. This asks
// `cortetsu-display-transaction lid` to reconcile the lid, the setting and
// the outputs: turn the internal panel off when the lid is closed and another
// output is active, and bring it back (same mode, position and scale) when
// the lid opens, the external output goes or the setting is turned off.
// The command is idempotent, so every cause only has to ask again: the lid,
// a resume, an output added or removed, the setting.
Scope {
    id: root

    // The services this reads; a test passes fakes (scripts/features/test-lid-monitor-runtime.py).
    property var session: CortetsuSession
    property var hypr: CortetsuHypr
    property bool wanted: CortetsuConfig.lidInternalOffWithExternal
    // The setting is only known once the preferences are read: asking before
    // would run with the default and undo what the user turned off.
    readonly property bool ready: CortetsuConfig.loaded

    readonly property string transactionPath: StandardPaths.writableLocation(StandardPaths.HomeLocation) + "/.local/bin/cortetsu-display-transaction"
    // The outputs Hyprland lists; a hotplug changes it.
    readonly property string outputs: (root.hypr.monitors?.values ?? []).map(monitor => monitor.name).join(",")
    property bool again: false

    function sync(): void { debounce.restart(); }

    function run(): void {
        if (!ready)
            return;
        // One at a time: a second ask waits for the answer to the first.
        if (lidSync.running) {
            again = true;
            return;
        }
        lidSync.command = [transactionPath, "lid", "--policy", root.wanted ? "on" : "off"];
        lidSync.running = true;
    }

    onOutputsChanged: sync()
    onWantedChanged: sync()
    onReadyChanged: sync()
    Component.onCompleted: sync()

    Connections {
        target: root.session
        function onLidChanged(): void { root.sync(); }
        function onResumed(): void { root.sync(); }
    }

    // A hotplug or a lid event arrives as a burst.
    Timer {
        id: debounce
        interval: 400
        onTriggered: root.run()
    }

    // startup inventory: cortetsu:display-lid-sync
    Process {
        id: lidSync
        stdout: StdioCollector {
            onStreamFinished: {
                try {
                    const answer = JSON.parse(text.trim());
                    if (answer.ok === false)
                        console.warn("cortetsu-lid:", answer.error ?? "the lid sync failed");
                } catch (error) {
                    console.warn("cortetsu-lid: unreadable answer from cortetsu-display-transaction");
                }
            }
        }
        onExited: {
            if (root.again) {
                root.again = false;
                root.run();
            }
        }
    }
}
