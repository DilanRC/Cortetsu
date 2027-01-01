pragma Singleton

import QtQuick
import Quickshell
import Quickshell.Io
import "NetTraffic.js" as Traffic

Singleton {
    id: root

    // Sampling runs only while a visible view holds a reference.
    property int consumers: 0

    // Everything below is one reading (NetTraffic.js): the totals, the rates
    // and the last point of the series never come from two moments. null is
    // «cannot be said», never zero.
    property var state: Traffic.empty()
    readonly property int historyLength: Traffic.HISTORY
    readonly property var downloadSpeed: state.downloadRate
    readonly property var uploadSpeed: state.uploadRate
    readonly property var downloadTotal: state.download
    readonly property var uploadTotal: state.upload
    readonly property var downloadHistory: state.downloads
    readonly property var uploadHistory: state.uploads
    readonly property var interfaces: state.interfaces
    // Which interfaces the totals add up, which are only listed because their
    // traffic already goes through one of those (VPN, bridges), and which
    // nobody has classified: with one of these there is no total.
    readonly property var counted: Traffic.names(state, "physical")
    readonly property var apart: Traffic.names(state, "logical")
    readonly property var pending: Traffic.names(state, "pending")
    // Those the last table did not get to say: their figures are older.
    readonly property var old: state.old
    // "none", "complete", "incomplete" or "partial".
    readonly property string attribution: state.attribution
    // The last read failed: the values shown are those of `readAt`.
    property bool stale: false
    property real readAt: 0

    // The set of interfaces the kinds are about, and the one that got no
    // answer: three tries, and then only if somebody asks.
    property string classified: ""
    property string refused: ""
    property int attempts: 0

    function stretches(series: var): var { return Traffic.stretches(series); }
    // «Sin dato» for null.
    function rateText(value: var): string {
        if (value === null || value === undefined)
            return qsTr("Sin dato");
        const amount = formatBytes(value);
        return qsTr("%1 %2/s").arg(amount.value.toFixed(amount.value < 10 ? 1 : 0)).arg(amount.unit);
    }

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
        const next = Traffic.sample(root.state, raw, clock.elapsedMs(), Traffic.indices(identity.text()));
        if (!next) {
            root.stale = true;
            return;
        }
        root.stale = false;
        root.readAt = Date.now();
        root.state = next;
        const now = Traffic.topology(next);
        if (now !== root.classified && !(now === root.refused && root.attempts >= 3))
            root.ask(now);
    }
    function ask(topology: string): void {
        if (kinds.running)
            return;
        kinds.asked = topology;
        kinds.running = true;
    }
    function answer(text: string, asked: string): void {
        const next = Traffic.classify(root.state, text, asked);
        if (next) {
            root.state = next;
            // An answer that leaves one out is used, and asked for once more.
            const again = Traffic.unanswered(next).length > 0 && !(root.refused === asked && root.attempts >= 2);
            root.classified = again ? "" : asked;
            root.refused = again ? asked : "";
            root.attempts = again ? 2 : 0;
            return;
        }
        // Cut short because nobody looks any more: nothing was answered.
        if (root.consumers === 0)
            return;
        // Late for an interface that came or went: the next reading asks again.
        if (asked !== Traffic.topology(root.state))
            return;
        root.attempts = root.refused === asked ? root.attempts + 1 : 1;
        root.refused = asked;
    }
    // By hand, with the page open.
    function reclassify(): void {
        root.attempts = 0;
        root.classified = "";
        if (root.attribution !== "none")
            root.ask(Traffic.topology(root.state));
    }

    onConsumersChanged: if (consumers === 0) kinds.running = false

    // Monotonic: setting the clock must not invent or hide traffic.
    ElapsedTimer { id: clock }

    // Read in place, like Memory and Cpu: a `cat` process every 2 s cost a fork
    // and an exec to read one procfs file.
    // Who has each name now, just before the counters.
    FileView {
        id: identity
        path: "/proc/net/igmp"
        printErrors: false
        onLoaded: netdev.reload()
        onLoadFailed: netdev.reload()
    }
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
            onStreamFinished: root.answer(text, kinds.asked)
        }
    }

    Timer {
        running: root.consumers > 0
        triggeredOnStart: true
        repeat: true
        interval: 2000
        onTriggered: identity.reload()
    }
}
