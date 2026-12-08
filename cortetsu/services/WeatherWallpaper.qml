pragma Singleton

import QtQml
import Quickshell
import "../modules"
import "WeatherWallpaperRule.js" as Rule

// Weather wallpapers (INT-PERS-03), opt-in. Reads the sky Weather already
// fetches from Open-Meteo; no request of its own. When the sky changes it
// applies a random image from <wallpapers>/clima/<sky>[-noche]; a missing
// folder leaves the wallpaper alone. While disabled Weather is not touched.
// Limit: Orbital's state is known only while its supervisor runs; with it
// stopped a still image replaces what Orbital would restore at login.
Singleton {
    id: root

    readonly property string integrationId: "INT-PERS-03"
    readonly property bool enabled: CortetsuConfig.integrationEnabled(integrationId)
    // Short-circuit: Weather is only created once the rule is on.
    readonly property var current: enabled ? Weather.cc : null
    readonly property string sky: current ? Rule.sky(current.weatherCode) : ""
    readonly property string key: sky ? `${sky}:${current.isDay}` : ""
    property string appliedKey: ""
    // One library rescan per sky when the catalog is still empty.
    property string rescannedFor: ""

    function evaluate(): void {
        if (!enabled || !key || key === appliedKey)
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
            appliedKey = key;
            return;
        }
        // Accepted: done for this sky. Refused: the watch below retries.
        if (CortetsuWallpapers.apply(target))
            appliedKey = key;
    }

    onKeyChanged: evaluate()
    onEnabledChanged: if (!enabled) { appliedKey = ""; rescannedFor = ""; }

    // Retries while this sky is pending: after a rescan, a busy apply or Orbital stopping.
    property Connections wallpapers: Connections {
        target: CortetsuWallpapers
        enabled: root.enabled && root.key !== root.appliedKey
        function onListChanged(): void { root.evaluate(); }
        function onApplyingChanged(): void { root.evaluate(); }
    }
    property Connections orbital: Connections {
        target: Orbital
        enabled: root.enabled && root.key !== root.appliedKey
        function onAnyRunningChanged(): void { root.evaluate(); }
    }
}
