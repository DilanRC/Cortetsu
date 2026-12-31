import QtQuick
import "../../modules"
import ".."
import "../WeatherWallpaperRule.js" as Rule

// Weather wallpapers (INT-PERS-03), opt-in: Integrations loads this file
// only while it and Open-Meteo (INT-INFO-01) are enabled. Reads the sky
// Weather already has; no request of its own. When the sky changes it
// applies a random image from <wallpapers>/clima/<sky>[-noche]; a missing
// folder leaves the wallpaper alone.
// Limit: Orbital's state is known only while its supervisor runs; with it
// stopped a still image replaces what Orbital would restore at login.
QtObject {
    id: root

    readonly property var current: Weather.cc
    readonly property string sky: current ? Rule.sky(current.weatherCode) : ""
    readonly property string key: sky ? `${sky}:${current.isDay}` : ""
    // Kept with the choice itself, so a restart does not take a wallpaper away
    // from who chose it.
    readonly property string appliedKey: CortetsuWallpapers.choice.sky
    // One library rescan per sky when the catalog is still empty.
    property string rescannedFor: ""
    // The sky already tried: one that failed waits for another sky or another
    // library, it is not asked for again at once.
    property string attemptedKey: ""

    function evaluate(): void {
        if (!CortetsuWallpapers.choiceLoaded)
            return;
        const verdict = Rule.decide(CortetsuWallpapers.choice, key, Date.now() / 1000);
        if (verdict === "adopt")
            CortetsuWallpapers.markSky(key);
        if (verdict !== "apply" || attemptedKey === key)
            return;
        // An animated Orbital wallpaper wins; retried when it stops.
        if (Orbital.anyRunning || CortetsuWallpapers.applying)
            return;
        const paths = CortetsuWallpapers.list.map(entry => entry.path);
        if (paths.length === 0 && rescannedFor !== key) {
            rescannedFor = key;
            CortetsuWallpapers.reload();
            return;
        }
        const target = Rule.pick(paths, CortetsuWallpapers.wallsdir, current.weatherCode, current.isDay, CortetsuWallpapers.actualCurrent);
        // No folder for this sky, or already showing it: nothing to do.
        if (!target || target === CortetsuWallpapers.actualCurrent) {
            CortetsuWallpapers.markSky(key);
            return;
        }
        // Accepted: done for this sky once it is on screen. Refused: the watch
        // below retries. Marked before: a failure answers from inside.
        attemptedKey = key;
        if (!CortetsuWallpapers.apply(target, "weather", key))
            attemptedKey = "";
    }

    onKeyChanged: {
        attemptedKey = "";
        evaluate();
    }
    Component.onCompleted: evaluate()

    // Retries while this sky is pending: after a rescan, a busy apply or Orbital stopping.
    property Connections wallpapers: Connections {
        target: CortetsuWallpapers
        enabled: root.key !== root.appliedKey
        function onListChanged(): void {
            root.attemptedKey = "";
            root.evaluate();
        }
        function onApplyingChanged(): void { root.evaluate(); }
        function onChoiceChanged(): void { root.evaluate(); }
        function onChoiceLoadedChanged(): void { root.evaluate(); }
    }
    property Connections orbital: Connections {
        target: Orbital
        enabled: root.key !== root.appliedKey
        function onAnyRunningChanged(): void { root.evaluate(); }
    }
}
