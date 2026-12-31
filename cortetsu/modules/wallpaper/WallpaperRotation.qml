import QtQuick
import Quickshell.Io
import "WallpaperRotation.js" as Policy
import "WallpaperLists.js" as Lists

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
    // WallpaperLists.js: the list in use and what is left out of any.
    property string list: ""
    property var lists: ({ labels: {}, excluded: [] })
    // What CortetsuWallpapers shows when there is no wallpaper yet.
    property string fallback: ""
    // { locked, gameMode, fullscreen, animated, weather } as booleans.
    property var context: ({})
    // Something with `applying`, `apply(path): bool` and the signal
    // `wallpaperApplyFailed(path, generation)`.
    property var applier: null
    property string statePath: ""
    property int tickMs: 30000
    // Tests inject a clock (seconds) and a random source.
    property real clock: 0
    property var random: null
    // How many images one tick may try when the one it picked cannot be used.
    property int maxAttempts: 3

    // What Settings shows.
    readonly property bool enabled: Policy.intervalSeconds(interval) > 0
    readonly property var pool: Lists.select(Policy.pool(paths, wallsdir), wallsdir, lists, list)
    property var played: []
    property real last: 0
    property string reason: ""
    readonly property var progress: Policy.progress(pool, played)
    property bool loaded: false

    // The image being checked, the one the applier is working on, and the
    // clock it had before (a failure gives it back, so the next tick retries).
    property string probing: ""
    property string asked: ""
    property real askedLast: 0
    property int attempts: 0
    property string seenCurrent: ""

    // The time is up and nothing holds it: the screens with a list of their
    // own change too, also when this one has no other image to show.
    signal turned()

    function now(): real { return clock > 0 ? clock : Math.floor(Date.now() / 1000); }

    function save(): void {
        if (statePath.length > 0 && loaded)
            store.setText(JSON.stringify({ played: played, last: last }));
    }

    // One decision. Returns "probing" (an image was picked; the applier is
    // asked once it loads), "waiting" (not due, paused or busy) or "empty"
    // (nothing else to show).
    function evaluate(): string {
        if (!enabled || !loaded)
            return "waiting";
        const armed = Policy.arm({ played: played, last: last }, now());
        if (armed.last !== last) {
            last = armed.last;
            save();
        }
        const seconds = Policy.intervalSeconds(interval);
        if (!moved && !Policy.due({ played: played, last: last }, now(), seconds)) {
            reason = "";
            return "waiting";
        }
        const ctx = Object.assign({}, context, { applying: applier?.applying === true });
        reason = Policy.pauseReason(ctx);
        if (reason.length > 0)
            return "waiting";
        turned();
        if (probing.length > 0 || asked.length > 0)
            return "waiting";
        attempts = 0;
        return attempt();
    }

    // Picks the next image and checks that it loads before the applier is
    // asked: an empty or damaged file never reaches path.txt.
    function attempt(): string {
        const next = Policy.pick(pool, played, current, random);
        moved = false;
        if (next === null) {
            reason = list ? "No hay otro fondo en la lista" : "No hay otro fondo en la carpeta";
            return "empty";
        }
        // Counted as shown now: an image that fails is not offered again in
        // this round.
        played = next.played;
        save();
        attempts += 1;
        probing = next.path;
        probe.source = "";
        probe.source = "file://" + next.path.split("/").map(encodeURIComponent).join("/");
        return "probing";
    }

    // The candidate did not work: try the next one, up to `maxAttempts` per
    // tick. The clock stays due, so the following tick tries again.
    function failed(why: string): void {
        probing = "";
        reason = why;
        if (attempts < maxAttempts)
            attempt();
    }

    function commit(path: string): void {
        probing = "";
        askedLast = last;
        asked = path;
        last = now();
        if (!applier || applier.apply(path, "rotation") !== true) {
            asked = "";
            last = askedLast;
            failed("No se pudo aplicar el fondo");
            return;
        }
        save();
    }

    // Another list, and the wallpaper on screen is not in it: do not wait for
    // the clock. A wallpaper chosen by hand afterwards is left alone.
    property bool moved: false
    // Later: `pool` may not have followed `list` yet inside its handler.
    onListChanged: Qt.callLater(followList)
    function followList(): void {
        moved = loaded && enabled && pool.length > 0 && !pool.includes(current);
        if (moved)
            evaluate();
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

    // Loads a thumbnail of the candidate: Error is a missing, empty or
    // damaged file.
    readonly property Image probe: Image {
        asynchronous: true
        cache: false
        visible: false
        sourceSize: Qt.size(32, 32)
        onStatusChanged: {
            if (root.probing.length === 0 || source.toString().length === 0)
                return;
            if (status === Image.Ready)
                root.commit(root.probing);
            else if (status === Image.Error)
                root.failed("Imagen no válida: " + root.probing.split("/").pop());
        }
    }

    // The applier gave up on the image the rotation asked for.
    readonly property Connections applierEvents: Connections {
        target: root.applier
        ignoreUnknownSignals: true
        function onWallpaperApplyFailed(path: string): void {
            if (root.asked.length === 0 || path !== root.asked)
                return;
            root.asked = "";
            root.last = root.askedLast;
            root.save();
            root.failed("No se pudo aplicar el fondo");
        }
    }

    // A wallpaper that the rotation did not ask for (a person chose it, or
    // Aleatorio did) starts the interval over.
    onCurrentChanged: {
        const previous = seenCurrent;
        seenCurrent = current;
        if (!loaded || !enabled)
            return;
        if (asked.length > 0 && current === asked) {
            asked = "";
            return;
        }
        if (previous.length === 0 || previous === fallback || previous === current)
            return;
        moved = false;
        if (last > 0) {
            last = now();
            save();
        }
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
