#!/usr/bin/env python3
"""Notification cards stay clickable wherever the Hub is anchored.

Runs the real Panels.qml and Regions.qml offscreen, on a private D-Bus session
and a temporary HOME, with one popup notification. For every Hub anchor it
checks that the input cutout of the drawers' mask covers the whole card in
window coordinates, including its dismiss button.
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
ANCHORS = ["top-left", "top-center", "top-right", "bottom-left", "bottom-center",
           "bottom-right", "middle-left", "middle-right"]

SHELL = """import QtQuick
import Quickshell
import "modules"
import "modules/bar" as Bar
import "modules/drawers"
import "components"
import "services"

ShellRoot {
    id: shell
    property int failures: 0
    property int step: -1
    property int phase: 0
    property real closedHeight: 0
    function note(key) { return Object.assign({}, fake, { key }); }
    // Five popups of one app are one slot; the cutout follows the stack as
    // the group opens and closes.
    function stack(name, ok) {
        const card = panels.notifications;
        const cut = cutout(regions);
        const c = card.mapToItem(null, 0, 0);
        const covered = cut && cut.x <= c.x + 0.5 && cut.y <= c.y + 0.5
            && cut.x + cut.width >= c.x + card.width - 0.5 && cut.y + cut.height >= c.y + card.height - 0.5
            && cut.height <= card.height + 24;
        const good = covered && ok;
        console.log(`REGION ${name} height=${Math.round(card.height)} cut=${cut ? Math.round(cut.height) : "none"} ${good ? "OK" : "FAIL"}`);
        if (!good) failures++;
    }
    readonly property var anchors: %ANCHORS%
    readonly property var screenRef: Quickshell.screens[0]
    readonly property ScreenState screenState: CortetsuShellState.forScreen(screenRef)
    readonly property var fake: ({ summary: "Prueba", body: "Cuerpo", appName: "App", actions: [], closed: false,
        popup: true, image: "", timeStr: "ahora", urgency: 1, hints: ({}), interactionActive: false, setInteracting(o, a) {}, close() {}, lock(o) {}, unlock(o) {} })

    function cutout(region) {
        for (const child of region.regions ?? [])
            if (child.panel === panels.notifications) return child;
        return null;
    }
    function find(item, test) {
        if (!item) return null;
        if (test(item)) return item;
        for (const c of item.children ?? []) { const f = find(c, test); if (f) return f; }
        return null;
    }

    FloatingWindow {
        id: win
        width: 1600; height: 900; visible: true
        readonly property real dragMaskPadding: 0
        Bar.BarWrapper { id: bar; screen: shell.screenRef; screenState: shell.screenState; popouts: null; fullscreen: false }
        Panels { id: panels; screen: shell.screenRef; screenState: shell.screenState; bar: bar; borderThickness: CortetsuConfig.borderThickness }
        Regions { id: regions; bar: bar; panels: panels; win: win }
    }

    Timer {
        interval: 700; repeat: true; running: true
        onTriggered: {
            if (shell.phase > 0) {
                const card = panels.notifications;
                if (shell.phase === 1) {
                    shell.closedHeight = card.height;
                    shell.stack("five-grouped", card.slots.length === 1 && card.height > 0);
                    card.toggle("app:App");
                } else if (shell.phase === 2) {
                    shell.stack("five-open", card.height > shell.closedHeight * 3);
                    card.toggle("app:App");
                } else {
                    shell.stack("five-closed-again", Math.abs(card.height - shell.closedHeight) < 2);
                    console.log(shell.failures === 0 ? "REGION_PASS" : "REGION_FAIL");
                    Qt.quit();
                }
                shell.phase++;
                return;
            }
            if (shell.step === -1) {
                CortetsuConfig.notificationOpenExpanded = true;
                Notifs.list = [shell.fake];
                Notifs.refreshCollections();
            } else {
                const name = shell.anchors[shell.step - 0];
                const card = panels.notifications;
                const button = shell.find(card, i => i.label === "Descartar" && i.visible);
                const cut = shell.cutout(regions);
                const c = card.mapToItem(null, 0, 0);
                const b = button ? button.mapToItem(null, 0, 0) : null;
                const ok = cut && card.visible && card.height > 0 && b
                    && cut.x <= c.x + 0.5 && cut.y <= c.y + 0.5
                    && cut.x + cut.width >= c.x + card.width - 0.5 && cut.y + cut.height >= c.y + card.height - 0.5
                    && cut.x <= b.x && cut.y <= b.y && cut.y + cut.height >= b.y + button.height;
                console.log(`REGION ${name} card=${Math.round(c.x)},${Math.round(c.y)} ${Math.round(card.width)}x${Math.round(card.height)} cut=${cut ? [cut.x, cut.y, cut.width, cut.height].map(Math.round) : "none"} button=${b ? Math.round(b.y) : "none"} ${ok ? "OK" : "FAIL"}`);
                if (!ok) shell.failures++;
            }
            shell.step++;
            if (shell.step >= shell.anchors.length) {
                CortetsuConfig.notificationOpenExpanded = false;
                Notifs.list = ["a", "b", "c", "d", "e"].map(key => shell.note(key));
                Notifs.refreshCollections();
                shell.phase = 1;
                return;
            }
            CortetsuConfig.bottomHub.anchor = shell.anchors[shell.step];
            CortetsuConfig.bottomHub.anchors = ({});
        }
    }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-notif-region-") as temporary:
    folder = Path(temporary)
    shutil.copytree(ROOT, folder, dirs_exist_ok=True,
                    ignore=shutil.ignore_patterns("*-rs", "target", "tests", "rescue", "shell.qml"))
    (folder / "shell.qml").write_text(SHELL.replace("%ANCHORS%", str(ANCHORS).replace("'", '"')))
    (folder / "home/.config/cortetsu").mkdir(parents=True)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(folder / "home"),
           "XDG_CONFIG_HOME": str(folder / "home/.config"), "XDG_STATE_HOME": str(folder / "state"),
           "XDG_CACHE_HOME": str(folder / "cache"), "QS_DISABLE_CRASH_HANDLER": "1"}
    for key in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"):
        env.pop(key, None)
    result = subprocess.run(["dbus-run-session", "--", "quickshell", "-p", str(folder / "shell.qml")],
                            env=env, capture_output=True, text=True, timeout=120)
    output = result.stdout + result.stderr
    lines = [l for l in output.splitlines() if "REGION" in l]
    print("\n".join(lines))
    assert "REGION_PASS" in output, output[-4000:]
print("PASS: notification cards are inside the input region for every Hub anchor")
