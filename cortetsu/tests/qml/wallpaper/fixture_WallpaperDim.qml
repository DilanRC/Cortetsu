import QtQuick
import QtQuick.Window
import Quickshell
import "modules/background"
import "theme"

// Runs as the shell.qml of a composed runtime, set up by
// scripts/features/test-wallpaper-dim-runtime.py. Drives the real
// WallpaperDimLayer (the host Background.qml uses) and its WallpaperDim.
// Prints WALLPAPER_DIM_PASS or WALLPAPER_DIM_FAIL.
ShellRoot {
    id: shell

    property int dimPreference: 0
    property bool wallpaperActive: true
    property int step: 0
    property bool acted: false
    property real deadline: 0
    property var log: []
    readonly property var layer: host.dimItem

    Window {
        id: scene
        visible: true
        width: 200
        height: 100

        WallpaperDimLayer {
            id: host
            anchors.fill: parent
            percent: shell.dimPreference
            available: shell.wallpaperActive
        }
    }

    // [name, action, condition]
    readonly property var steps: [
        ["at 0 % there is no layer at all", () => { CortetsuDesign.reducedMotion = true; },
            () => shell.layer === null],
        ["40 % creates it at 40 % opacity and it takes no input", () => { shell.dimPreference = 40; },
            () => shell.layer !== null && Math.abs(shell.layer.opacity - 0.4) < 1e-6 && shell.layer.enabled === false],
        ["a value above 80 % is clamped", () => { shell.dimPreference = 100; },
            () => Math.abs(shell.layer.opacity - 0.8) < 1e-6],
        ["a negative value is no dim", () => { shell.dimPreference = -5; },
            () => shell.layer === null],
        ["it is back at once under reduced motion", () => { shell.dimPreference = 60; },
            () => shell.layer !== null && Math.abs(shell.layer.opacity - 0.6) < 1e-6 && CortetsuDesign.motionStandardMs === 0],
        ["no wallpaper to dim, no new layer once the old one is gone", () => { shell.dimPreference = 0; shell.wallpaperActive = false; },
            () => shell.layer === null],
        ["a preference set while the wallpaper is off makes no layer", () => { shell.dimPreference = 50; },
            () => shell.layer === null],
        ["with motion the layer fades in", () => { CortetsuDesign.reducedMotion = false; shell.wallpaperActive = true; },
            () => shell.layer !== null && Math.abs(shell.layer.opacity - 0.5) < 1e-6 && host.fadeMs > 0
                && shell.layer.fadeMs === host.fadeMs && host.fadeMs === CortetsuDesign.motionStandardMs],
        ["and out, and is unloaded when the fade ends", () => { shell.dimPreference = 0; },
            () => shell.layer === null]
    ]

    Timer {
        interval: 50
        repeat: true
        running: true
        onTriggered: {
            if (shell.step >= shell.steps.length) {
                stop();
                console.log("WALLPAPER_DIM_PASS " + shell.log.length);
                Qt.quit();
                return;
            }
            const [name, action, condition] = shell.steps[shell.step];
            if (!shell.acted) {
                shell.acted = true;
                shell.deadline = Date.now() + 5000;
                action();
                return;
            }
            if (condition()) {
                shell.log = shell.log.concat([`ok ${name}`]);
                shell.step += 1;
                shell.acted = false;
            } else if (Date.now() >= shell.deadline) {
                stop();
                console.error(`WALLPAPER_DIM_FAIL ${name}: preference=${shell.dimPreference} layer=${shell.layer} opacity=${shell.layer?.opacity}`);
                Qt.quit();
            }
        }
    }
}
