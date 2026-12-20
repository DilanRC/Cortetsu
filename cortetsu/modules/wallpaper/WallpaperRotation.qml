import QtQuick
import Quickshell.Io
import "WallpaperRotation.js" as Policy

// Automatic wallpaper rotation. It owns the clock and the state file; the
// policy (what is due, why it waits, which image) is WallpaperRotation.js and
// the change itself goes through `applier.apply(path)`, the same path as a
// manual change, so the palette follows exactly as it does then.
//
// ponytail: a 30 s tick compares wall-clock time instead of one long timer.
// A long Timer does not count suspend, and a tick also notices at once that
// a pause (lock, game, fullscreen) has ended. Revisit if a tick ever shows
// in the idle baseline (scripts/verification/idle-baseline.py).
QtObject {
    id: root

    // "off", "15m", "30m", "1h", "3h" or "1d".
    property string interval: "off"
    // Every image path the wallpaper folder holds (CortetsuWallpapers.list).
    property var paths: []
    property string wallsdir: ""
    property string current: ""
    // { locked, gameMode, fullscreen, animated, weather } as booleans.
    property var context: ({})
    // Something with `applying` and `apply(path): bool`.
    property var applier: null
    property string statePath: ""
    property int tickMs: 30000
    // Tests inject a clock (seconds) and a random source.
    property real clock: 0
    property var random: null

    // What Settings shows.
    readonly property bool enabled: Policy.intervalSeconds(interval) > 0
    readonly property var pool: Policy.pool(paths, wallsdir)
    property var played: []
    property real last: 0
    property string reason: ""
    readonly property var progress: Policy.progress(pool, played)
    property bool loaded: false

    function now(): real { return clock > 0 ? clock : Math.floor(Date.now() / 1000); }

    function save(): void {
        if (statePath.length > 0 && loaded)
            store.setText(JSON.stringify({ played: played, last: last }));
    }

    // One decision. Returns "applied", "waiting" (not due or paused) or
    // "empty" (nothing else to show).
    function evaluate(): string {
        if (!enabled || !loaded)
            return "waiting";
        const armed = Policy.arm({ played: played, last: last }, now());
        if (armed.last !== last) {
            last = armed.last;
            save();
        }
        const seconds = Policy.intervalSeconds(interval);
        if (!Policy.due({ played: played, last: last }, now(), seconds)) {
            reason = "";
            return "waiting";
        }
        const ctx = Object.assign({}, context, { applying: applier?.applying === true });
        reason = Policy.pauseReason(ctx);
        if (reason.length > 0)
            return "waiting";
        const next = Policy.pick(pool, played, current, random);
        if (next === null) {
            reason = "No hay otro fondo en la carpeta";
            return "empty";
        }
        if (!applier || applier.apply(next.path) !== true)
            return "waiting";
        // Counted when asked, not when confirmed: a failing image must not be
        // retried every tick.
        played = next.played;
        last = now();
        save();
        return "applied";
    }

    onIntervalChanged: {
        // Switching it on starts the clock then; switching it off forgets it.
        // (`enabled` may not have followed `interval` yet inside this handler.)
        if (Policy.intervalSeconds(interval) === 0) {
            reason = "";
            if (last !== 0) { last = 0; save(); }
        }
        Qt.callLater(evaluate);
    }

    readonly property FileView store: FileView {
        path: root.statePath
        blockLoading: false
        printErrors: false
        atomicWrites: true
        onLoaded: {
            const state = Policy.sanitiseState(text());
            root.played = state.played;
            root.last = state.last;
            root.loaded = true;
            // Writing from inside the load's own signal drops that operation.
            Qt.callLater(root.evaluate);
        }
        onLoadFailed: { root.loaded = true; Qt.callLater(root.evaluate); }
    }

    readonly property Timer ticker: Timer {
        // A cadence, not an animation: a motion token is 0 under reduced motion.
        interval: root.tickMs
        repeat: true
        running: root.enabled && root.loaded
        onTriggered: root.evaluate()
    }
}
