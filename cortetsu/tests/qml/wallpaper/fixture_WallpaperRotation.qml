import QtQuick
import Quickshell
import Quickshell.Io
import "modules/wallpaper"

// Runs as the shell.qml of a composed runtime, set up by
// scripts/features/test-wallpaper-rotation-runtime.py (private HOME, no
// compositor). Drives the real WallpaperRotation (clock, state file, Timer)
// against a double of the wallpaper applier.
// Prints WALLPAPER_ROTATION_PASS or WALLPAPER_ROTATION_FAIL.
ShellRoot {
    id: shell

    readonly property string walls: Quickshell.env("WALLS_DIR")
    function w(name: string): string { return `${walls}/${name}`; }
    property real roll: 0
    property bool disabled: false
    property var failing: []
    readonly property string stateFile: `${Quickshell.env("XDG_STATE_HOME")}/cortetsu/wallpaper/rotation.json`
    property var extra: []
    readonly property var wallpapers: [
        w("a.png"), w("b.png"), w("c.png"), w("d.webp"), w("sub/e.jpg"),
        w("clima/lluvia.png"), w("notes.txt")
    ].concat(extra)
    property real now: 1000000
    property bool locked: false
    property bool gameMode: false
    property bool fullscreen: false
    property bool animated: false
    property var applied: []
    property int step: 0
    property bool acted: false
    property real deadline: 0
    property real actedAt: 0
    property var log: []
    property var second: null
    property var third: null

    function saved(): var {
        probe.reload();
        try { return JSON.parse(probe.text()); } catch (error) { return null; }
    }
    // The ticker (30 ms here) has had several chances to act.
    function settled(): bool { return Date.now() - shell.actedAt > 300; }
    function at(seconds: real): void { shell.now = 1000000 + seconds; }

    QtObject {
        id: applier
        property bool applying: false
        signal wallpaperApplyFailed(string path, int generation)
        // The real service confirms through path.txt; the double does it at
        // once, or reports a failure for the paths listed in shell.failing.
        function apply(path: string): bool {
            shell.applied = shell.applied.concat([path]);
            if (shell.failing.includes(path))
                Qt.callLater(() => applier.wallpaperApplyFailed(path, 1));
            else
                rotation.current = path;
            return true;
        }
    }

    WallpaperRotation {
        id: rotation
        interval: "15m"
        paths: shell.wallpapers
        wallsdir: shell.walls
        current: shell.walls + "/a.png"
        fallback: "/fallback.webp"
        applier: applier
        statePath: shell.stateFile
        tickMs: 30
        clock: shell.now
        random: () => shell.roll
        context: ({ disabled: shell.disabled, locked: shell.locked, gameMode: shell.gameMode, fullscreen: shell.fullscreen,
                    animated: shell.animated, weather: false })
    }

    Component { id: secondComponent; WallpaperRotation { interval: "off"; statePath: shell.stateFile } }

    FileView { id: probe; path: shell.stateFile; blockAllReads: true; printErrors: false }
    FileView { id: writer; path: shell.stateFile; printErrors: false }

    readonly property var round: [w("b.png"), w("c.png"), w("d.webp"), w("sub/e.jpg")]

    // [name, action, condition]
    readonly property var steps: [
        ["switching on arms the clock and applies nothing", () => {},
            () => rotation.loaded && shell.settled() && shell.applied.length === 0 && shell.saved()?.last === 1000000],
        ["one second short of 15 minutes does nothing", () => shell.at(899),
            () => shell.settled() && shell.applied.length === 0],
        ["at 15 minutes it applies the first image of the round", () => shell.at(900),
            () => shell.applied.length === 1 && shell.applied[0] === w("b.png")
                && JSON.stringify(shell.saved()?.played) === JSON.stringify([w("a.png"), w("b.png")])
                && shell.saved()?.last === 1000900],
        ["a locked desktop waits and says why", () => { shell.locked = true; shell.at(1800); },
            () => shell.settled() && shell.applied.length === 1 && rotation.reason === "Escritorio bloqueado"],
        ["unlocking applies at once, not an interval later", () => { shell.locked = false; },
            () => shell.applied.length === 2 && shell.applied[1] === w("c.png") && rotation.reason === ""],
        ["game mode, fullscreen and an animated wallpaper wait too", () => { shell.gameMode = true; shell.at(2700); },
            () => shell.settled() && shell.applied.length === 2 && rotation.reason === "Modo juego activo"],
        ["fullscreen waits", () => { shell.gameMode = false; shell.fullscreen = true; },
            () => shell.settled() && shell.applied.length === 2 && rotation.reason === "Pantalla completa"],
        ["an animated wallpaper waits", () => { shell.fullscreen = false; shell.animated = true; },
            () => shell.settled() && shell.applied.length === 2 && rotation.reason === "Fondo animado activo"],
        ["an apply in flight waits", () => { shell.animated = false; applier.applying = true; },
            () => shell.settled() && shell.applied.length === 2 && rotation.reason === "Aplicando otro fondo"],
        ["when everything clears it applies the next one", () => { applier.applying = false; },
            () => shell.applied.length === 3 && shell.applied[2] === w("d.webp")],
        ["the last image of the round", () => shell.at(3600),
            () => shell.applied.length === 4 && shell.applied[3] === w("sub/e.jpg")],
        ["no image repeats inside a round and the weather folder and files that are not images stay out",
            () => {},
            () => JSON.stringify(shell.applied) === JSON.stringify(shell.round)
                && rotation.progress.seen === 5 && rotation.progress.total === 5],
        ["an exhausted round starts another without repeating the current image", () => shell.at(4500),
            () => shell.applied.length === 5 && shell.applied[4] === w("a.png")
                && JSON.stringify(shell.saved()?.played) === JSON.stringify([w("sub/e.jpg"), w("a.png")])],
        ["a second instance reads the saved index", () => { shell.second = secondComponent.createObject(shell); },
            () => shell.second.loaded && shell.second.last === 1004500
                && JSON.stringify(shell.second.played) === JSON.stringify([w("sub/e.jpg"), w("a.png")])],
        ["switching it off forgets the clock and never applies", () => { rotation.interval = "off"; shell.at(100000); },
            () => shell.settled() && shell.applied.length === 5 && shell.saved()?.last === 0],
        ["switching it on again re-arms instead of applying", () => { rotation.interval = "1h"; },
            () => shell.settled() && shell.applied.length === 5 && shell.saved()?.last === 1100000],
        ["off again, so nothing else writes the file", () => { rotation.interval = "off"; },
            () => shell.settled() && shell.saved()?.last === 0],
        ["a damaged file is damaged", () => writer.setText("{not json"),
            () => shell.saved() === null],
        ["a damaged file reads as an empty state", () => { shell.third = secondComponent.createObject(shell); },
            () => shell.third.loaded && shell.third.played.length === 0 && shell.third.last === 0]
        ,
        ["back on, with an empty and a damaged file among the candidates; the clock only arms", () => {
                shell.extra = [shell.w("zbad.png"), shell.w("zempty.png")];
                shell.roll = 0.99;
                rotation.interval = "15m";
                shell.at(200000);
            },
            () => shell.settled() && shell.applied.length === 5 && rotation.last === 1200000],
        ["a tick tries at most maxAttempts images and the bad ones never reach the applier", () => {
                rotation.tickMs = 600;
                rotation.maxAttempts = 2;
                shell.at(201000);
            },
            () => shell.applied.length === 5 && rotation.probing === "" && rotation.reason.indexOf("Imagen no válida") === 0
                && rotation.last === 1200000],
        ["the next tick goes on with another image", () => {},
            () => shell.applied.length === 6 && shell.applied[5] === shell.w("d.webp")
                && rotation.last === 1201000
                && shell.saved()?.played.includes(shell.w("zempty.png")) && shell.saved()?.played.includes(shell.w("zbad.png"))],
        ["when the applier fails the next image is tried at once and the clock is kept", () => {
                rotation.tickMs = 30;
                rotation.maxAttempts = 3;
                shell.roll = 0;
                shell.failing = [shell.w("b.png")];
                shell.at(202000);
            },
            () => shell.applied.length === 8 && shell.applied[6] === shell.w("b.png") && shell.applied[7] === shell.w("c.png")
                && rotation.current === shell.w("c.png") && shell.settled() && shell.saved()?.last === 1202000],
        ["a wallpaper chosen by hand starts the interval over", () => { shell.at(202300); rotation.current = shell.w("a.png"); },
            () => shell.saved()?.last === 1202300 && rotation.last === 1202300],
        ["a rotation stays quiet while Cortetsu is not putting the wallpaper", () => { shell.failing = []; shell.disabled = true; shell.at(210000); },
            () => shell.settled() && shell.applied.length === 8 && rotation.reason === "Fondo desactivado"],
        ["and goes on when it does", () => { shell.disabled = false; },
            () => shell.applied.length === 9],
        ["another list changes the wallpaper without waiting for the clock", () => {
                rotation.lists = { labels: { uno: [shell.w("sub/e.jpg")], ida: [shell.w("borrada.png")], nada: [] }, excluded: [] };
                rotation.current = shell.w("a.png");
                rotation.list = "label:uno";
            },
            () => shell.settled() && shell.applied.length === 10 && shell.applied[9] === shell.w("sub/e.jpg")],
        ["a spent list says so and keeps the wallpaper", () => shell.at(220000),
            () => shell.settled() && shell.applied.length === 10 && rotation.reason === "No hay otro fondo en la lista"],
        ["a deleted file is not put on", () => { shell.extra = [shell.w("borrada.png")]; rotation.list = "label:ida"; },
            () => shell.settled() && shell.applied.length === 10 && rotation.current === shell.w("sub/e.jpg")],
        ["an excluded one is skipped in the whole folder", () => {
                shell.extra = [];
                rotation.lists = { labels: {}, excluded: shell.round.concat([shell.w("a.png")]) };
                rotation.list = "";
                shell.at(230000);
            },
            () => shell.settled() && rotation.pool.length === 0 && shell.applied.length === 10]
    ]

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            if (shell.step >= shell.steps.length) {
                stop();
                console.log("WALLPAPER_ROTATION_PASS " + shell.log.length);
                Qt.quit();
                return;
            }
            const [name, action, condition] = shell.steps[shell.step];
            if (!shell.acted) {
                shell.acted = true;
                shell.deadline = Date.now() + 5000;
                shell.actedAt = Date.now();
                action();
                return;
            }
            if (condition()) {
                shell.log = shell.log.concat([`ok ${name}`]);
                shell.step += 1;
                shell.acted = false;
            } else if (Date.now() >= shell.deadline) {
                stop();
                console.error(`WALLPAPER_ROTATION_FAIL ${name}: applied=${JSON.stringify(shell.applied)} reason=${rotation.reason} saved=${JSON.stringify(shell.saved())}`);
                Qt.quit();
            }
        }
    }
}
