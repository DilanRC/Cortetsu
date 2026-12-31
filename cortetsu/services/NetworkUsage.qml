pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "NetTraffic.js" as Traffic

Singleton {
    id: root

    // Sampling runs only while a visible view holds a reference.
    property int consumers: 0

    readonly property int historyLength: 30
    property real downloadSpeed: 0
    property real uploadSpeed: 0
    property real downloadTotal: 0
    property real uploadTotal: 0
    property list<var> downloadHistory: []
    property list<var> uploadHistory: []
    // Per interface: counters, baseline epoch, rate and kind (NetTraffic.js).
    property var state: Traffic.empty()
    readonly property var interfaces: state.interfaces
    // Which interfaces the totals add up, and which are only listed because
    // their traffic already goes through one of those (VPN, bridges).
    readonly property var counted: Traffic.names(state, true)
    readonly property var apart: Traffic.names(state, false)
    // An interface nobody could classify is added, and the total says so.
    readonly property bool attributionComplete: state.complete
    // The last read failed: the values shown are the previous ones.
    property bool stale: false
    property string classified: ""

    function formatBytes(value: real): var {
        const units = ["B", "KiB", "MiB", "GiB", "TiB"];
        let amount = Math.max(0, value);
        let index = 0;
        while (amount >= 1024 && index < units.length - 1) {
            amount /= 1024;
            index++;
        }
        return { value: amount, unit: units[index] };
    }

    function formatBytesRate(value: real): var { return formatBytes(value) }

    function readStats(raw: string): void {
        const next = Traffic.sample(root.state, raw, clock.elapsedMs());
        if (!next) {
            root.stale = true;
            return;
        }
        root.stale = false;
        root.state = next;
        root.downloadSpeed = next.downloadRate;
        root.uploadSpeed = next.uploadRate;
        root.downloadTotal = next.download;
        root.uploadTotal = next.upload;
        root.downloadHistory = root.downloadHistory.concat([next.downloadRate]).slice(-root.historyLength);
        root.uploadHistory = root.uploadHistory.concat([next.uploadRate]).slice(-root.historyLength);
        const names = Object.keys(next.interfaces).sort().join(" ");
        if (names !== root.classified && !kinds.running) {
            kinds.asked = names;
            kinds.running = true;
        }
    }

    // Monotonic: setting the clock must not invent or hide traffic.
    ElapsedTimer { id: clock }

    // Read in place, like Memory and Cpu: a `cat` process every 2 s cost a fork
    // and an exec to read one procfs file.
    FileView {
        id: netdev
        path: "/proc/net/dev"
        onLoaded: root.readStats(text())
        onLoadFailed: root.stale = true
    }

    // Only when the set of interfaces changes. `device` is a link to the
    // hardware; without it the kernel made the interface up.
    // startup inventory: cortetsu:network-interface-kinds (while traffic shows, when an interface appears or goes)
    Process {
        id: kinds
        property string asked: ""
        command: [`${Quickshell.env("HOME")}/.local/bin/cortetsu-hardware-probe`, "--interfaces"]
        stdout: StdioCollector {
            onStreamFinished: {
                root.state = Traffic.classify(root.state, text);
                root.classified = kinds.asked;
            }
        }
    }

    Timer {
        running: root.consumers > 0
        triggeredOnStart: true
        repeat: true
        interval: 2000
        onTriggered: netdev.reload()
    }
}
