pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell
import Quickshell.Io
import ".."
import "WorldClockModel.js" as Model

// The shell side of the world clock, one instance for the whole shell:
// - the chosen zones, kept in CortetsuConfig (preferences.json);
// - a report from `cortetsu-worldclock now`, asked for when the zones change
//   and again only when an offset is about to change (DST), never by the
//   minute: between asks the card adds each zone's offset to the clock here;
// - zone search and the "this local time, there" comparison, one helper call
//   per request. Nothing touches the network.
// The minute tick runs only while a card is on screen (`consumers`).
QtObject {
    id: root

    readonly property var zones: Model.sanitise(CortetsuConfig.worldClockZones)
    readonly property bool full: Model.isFull(zones)
    readonly property bool twelveHour: CortetsuConfig.useTwelveHourClock
    property int consumers: 0

    property var report: null
    property real nowEpoch: Date.now() / 1000
    readonly property var rows: Model.rows(report, nowEpoch, twelveHour)
    readonly property var localRow: Model.localRow(report, nowEpoch, twelveHour)

    // The comparison: a local time chosen by the user and its report.
    property var comparison: null
    property string comparisonTime: ""
    readonly property bool comparing: comparison !== null
    readonly property var comparisonRows: comparing ? Model.rows(comparison, comparison.epoch, twelveHour) : []
    readonly property var comparisonLocal: comparing ? Model.localRow(comparison, comparison.epoch, twelveHour) : null
    property string error: ""

    property var results: []
    property string query: ""
    readonly property bool searching: query.trim().length > 0

    readonly property string helperPath: `${Quickshell.env("HOME")}/.local/bin/cortetsu-worldclock`

    function addZone(zone: string): void {
        CortetsuConfig.worldClockZones = Model.add(CortetsuConfig.worldClockZones, zone);
    }

    function removeZone(zone: string): void {
        CortetsuConfig.worldClockZones = Model.remove(CortetsuConfig.worldClockZones, zone);
    }

    function setQuery(text: string): void {
        query = text;
        if (!searching) {
            results = [];
            lookup.stop();
        } else {
            lookup.restart();
        }
    }

    // Empty text goes back to the live clocks.
    function compare(time: string): void {
        error = "";
        if (String(time).trim().length === 0) {
            comparison = null;
            comparisonTime = "";
            return;
        }
        if (!Model.validClock(time)) {
            error = qsTr("Escribe la hora como HH:MM, por ejemplo 14:00");
            return;
        }
        comparisonTime = String(time).trim();
        askConvert.request(Model.convertArguments(comparisonTime, zones));
    }

    function refresh(): void {
        root.nowEpoch = Date.now() / 1000;
        askNow.request(Model.nowArguments(zones));
    }

    function tick(): void {
        root.nowEpoch = Date.now() / 1000;
        if (Model.isStale(report, nowEpoch))
            refresh();
    }

    onZonesChanged: {
        // A changed list invalidates both reports; the comparison is redone.
        if (consumers > 0 || report !== null)
            refresh();
        if (comparing)
            askConvert.request(Model.convertArguments(comparisonTime, zones));
    }
    onConsumersChanged: {
        if (consumers > 0) {
            minute.interval = Model.msToNextMinute(Date.now());
            minute.restart();
            tick();
        } else {
            minute.stop();
        }
    }

    property WorldClockCall askNow: WorldClockCall {
        helperPath: root.helperPath
        onFinished: text => {
            const next = Model.parseReport(text);
            if (next)
                root.report = next;
        }
    }
    property WorldClockCall askConvert: WorldClockCall {
        helperPath: root.helperPath
        onFinished: text => {
            const next = Model.parseReport(text);
            if (next)
                root.comparison = next;
        }
    }
    property WorldClockCall askSearch: WorldClockCall {
        helperPath: root.helperPath
        onFinished: text => {
            if (root.searching)
                root.results = Model.parseResults(text);
        }
    }

    property Timer lookup: Timer {
        interval: 150
        onTriggered: root.askSearch.request(Model.searchArguments(root.query))
    }

    // Ticks on the minute, together with every other clock.
    property Timer minute: Timer {
        repeat: false
        onTriggered: {
            root.tick();
            interval = Model.msToNextMinute(Date.now());
            start();
        }
        Component.onCompleted: interval = Model.msToNextMinute(Date.now())
    }
}
