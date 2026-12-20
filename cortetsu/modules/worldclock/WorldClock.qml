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
    // Why an add was refused (already there, list full); not a compare error.
    property string notice: ""

    property var results: []
    // The query `results` answers; Enter only trusts them while it is the
    // text now in the field and no newer search is pending or running.
    property string resultsFor: ""
    property string query: ""
    readonly property bool resultsCurrent: searching && resultsFor === query.trim()
        && !lookup.running && !askSearch.running && askSearch.pending === null
    readonly property bool searching: query.trim().length > 0

    readonly property string helperPath: `${Quickshell.env("HOME")}/.local/bin/cortetsu-worldclock`

    // True when the zone was added. A refused add says why and changes
    // nothing: no assignment, so no helper call and no save.
    function addZone(zone: string): bool {
        const outcome = Model.addOutcome(CortetsuConfig.worldClockZones, zone);
        if (outcome === "duplicate") {
            notice = qsTr("Ya está en la lista");
            return false;
        }
        if (outcome === "full") {
            notice = qsTr("Máximo 12 zonas: quita una para añadir otra");
            return false;
        }
        if (outcome !== "added")
            return false;
        notice = "";
        CortetsuConfig.worldClockZones = Model.add(CortetsuConfig.worldClockZones, zone);
        return true;
    }

    function removeZone(zone: string): void {
        if (!zones.includes(zone))
            return;
        notice = "";
        CortetsuConfig.worldClockZones = Model.remove(CortetsuConfig.worldClockZones, zone);
    }

    function setQuery(text: string): void {
        query = text;
        notice = "";
        if (!searching) {
            results = [];
            resultsFor = "";
            lookup.stop();
        } else {
            lookup.restart();
        }
    }

    property string comparisonDay: ""

    function clearComparison(): void {
        comparison = null;
        comparisonTime = "";
        comparisonDay = "";
    }

    // Empty text goes back to the live clocks.
    function compare(time: string): void {
        error = "";
        if (String(time).trim().length === 0) {
            clearComparison();
            return;
        }
        if (!Model.validClock(time)) {
            error = qsTr("Escribe la hora como HH:MM, por ejemplo 14:00");
            return;
        }
        comparisonTime = String(time).trim();
        comparisonDay = Model.dayKey(Date.now());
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
        // A comparison is for the day it was made.
        if (comparing && Model.dayKey(Date.now()) !== comparisonDay)
            clearComparison();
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
            // Nobody is looking: the next opening starts from the live clocks.
            clearComparison();
            error = "";
            notice = "";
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
            // Only the answer to what is typed now; an older one is dropped.
            const asked = Model.parseQuery(text);
            if (root.searching && asked === root.query.trim()) {
                root.results = Model.parseResults(text);
                root.resultsFor = asked;
            }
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
