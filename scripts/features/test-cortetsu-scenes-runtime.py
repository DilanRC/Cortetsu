#!/usr/bin/env python3
"""Scenes on the real services: a trial lives in memory, Escape gives the desktop
back, confirming is one step that can be undone, and a file from a newer
version, a damaged one or a folder that cannot be written loses nothing."""
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

SHELL = '''import QtQuick
import Quickshell
import Quickshell.Io
import "modules"
import "modules/desktop"
import "modules/settings/sections"
import "services"

ShellRoot {
    id: root
    readonly property string mode: Quickshell.env("SCENE_MODE")
    readonly property string monitor: "eDP-1"
    readonly property var panel: Quickshell.screens.find(screen => screen.name === monitor) ?? null
    property int step: 0
    property string first: ""
    property string before: ""
    property string sceneId: ""

    QtObject { id: context; property var screen: Quickshell.screens[0]; property var screenState: ({ settings: false }) }
    FloatingWindow {
        implicitWidth: 900; implicitHeight: 1400
        ScenesSection { id: section; width: 860; context: context }
        ScenePreviewSummary { id: summary; width: 320 }
    }
    FloatingWindow {
        implicitWidth: 900; implicitHeight: 1400
        ScreensSection { id: screens; width: 860; context: context }
    }
    FileView { id: disk; path: `${Quickshell.env("XDG_CONFIG_HOME")}/cortetsu/preferences.json`; blockLoading: true }

    function saved(): string { disk.reload(); disk.waitForJob(); return JSON.stringify(JSON.parse(disk.text()).desktopWidgets); }
    function list(): string { return JSON.stringify(DesktopWidgets.items); }
    function fail(message: string): void { console.log("SCENES_FAIL", root.mode, root.step, message); Qt.exit(1); }
    function need(condition: bool, message: string): bool { if (!condition) fail(message); return condition; }
    function done(): void { console.log("SCENES_OK", root.mode); Qt.quit(); }

    readonly property var steps: [
        () => {
            need(panel && DesktopScenes.outputs.length === 2, `monitors: ${JSON.stringify(DesktopScenes.outputs)}`);
            const clock = DesktopWidgets.add("clock", monitor);
            const note = DesktopWidgets.add("note", monitor);
            DesktopWidgets.update(note, { text: "privado", cx: 0.7, cy: 0.7 });
            DesktopWidgets.update(clock, { cx: 0.1, cy: 0.1 });
            sceneId = DesktopScenes.save("  Trabajo  ");
            const twin = DesktopScenes.save("Trabajo");
            need(sceneId && twin && twin !== sceneId, "the same name replaced a scene");
            need(DesktopScenes.remove(twin), "remove");
            need(!DesktopScenes.exportText(sceneId).includes("privado"), "the note's text was exported");
            DesktopWidgets.update(clock, { cx: 0.9, cy: 0.9, size: "l" });
            DesktopWidgets.add("memory", monitor);
            CortetsuConfig.setScreenOverride(panel, "bottomHub.hidden", "tray");
            section.openId = sceneId;
        },
        () => { before = saved(); first = list(); return need(before === first, `not saved yet ${before} ${first}`); },
        () => {
            need(DesktopScenes.preview(sceneId), "preview");
            need(list() !== first, "the trial shows nothing");
            need(CortetsuConfig.forScreen(panel, "bottomHub.hidden") === "", "the Hub is not on trial");
            need(summary.children.length > 3, "the summary says nothing");
        },
        () => {
            need(saved() === before, "a trial reached the disk");
            if (mode === "cut") { console.log("SCENES_CUT"); return; }
            DesktopScenes.cancel();
            need(list() === first, "Escape did not give the desktop back");
            need(CortetsuConfig.forScreen(panel, "bottomHub.hidden") === "tray", "Escape lost the Hub");
            DesktopWidgets.beginSession();
            DesktopScenes.preview(sceneId);
            // Moved by hand during the trial: kept on confirming.
            const id = DesktopWidgets.items.find(item => item.type === "note").id;
            DesktopWidgets.update(id, { size: "s" });
            const wanted = list();
            need(DesktopScenes.confirm(), "confirm");
            need(!DesktopScenes.previewing && list() === wanted, "confirming changed what was shown");
            need(DesktopWidgets.historyIndex === 1, `confirming is ${DesktopWidgets.historyIndex} steps`);
        },
        () => {
            need(saved() === list(), "the scene was not saved");
            need(DesktopScenes.undo() && list() === first, `undo: ${list()} / ${first}`);
            need(CortetsuConfig.forScreen(panel, "bottomHub.hidden") === "tray", "undo lost the Hub");
            need(!DesktopScenes.canUndo, "undo twice");
            // A context does not throw away a trial somebody has open.
            DesktopScenes.preview(sceneId);
            need(!DesktopScenes.applyNow(sceneId) && DesktopScenes.previewing && DesktopScenes.suggested === sceneId, "a context took the trial away");
            DesktopScenes.cancel();
            DesktopScenes.suggested = "";
            // A plan made for another set of monitors is not confirmed.
            DesktopScenes.preview(sceneId);
            DesktopScenes.plannedFor = "other";
            need(!DesktopScenes.confirm() && DesktopScenes.previewing && DesktopScenes.plannedFor === DesktopScenes.topology, "an old plan was applied");
            DesktopScenes.cancel();
            need(DesktopScenes.importText("{") === "" && DesktopScenes.error !== "" && DesktopScenes.scenes.length === 1, "a failed import");
            need(DesktopScenes.importText(DesktopScenes.exportText(sceneId)) !== "" && DesktopScenes.scenes.length === 2, "import");
            need(DesktopScenes.rename(sceneId, "Casa") && DesktopScenes.find(sceneId).label === "Casa" && !DesktopScenes.rename(sceneId, " "), "rename");
        },
        () => { if (need(saved() === first, "undo was not saved")) done(); }
    ]

    Timer {
        interval: 700; running: true; repeat: true
        onTriggered: {
            if (!CortetsuConfig.loaded || DesktopScenes.state === "loading")
                return;
            if (root.mode === "future") {
                root.need(DesktopScenes.state === "future" && DesktopScenes.save("x") === "", "a newer file was written over");
                root.done();
            } else if (["broken", "empty", "partial", "denied"].includes(root.mode)) {
                if (root.step++ === 0) {
                    root.need(DesktopScenes.state === root.mode && DesktopScenes.error !== "", `said ${DesktopScenes.state}`);
                    root.need(DesktopScenes.save("x") === "" && !DesktopScenes.rename("scene-aaaa1", "y"), "an ordinary change reached a file in doubt");
                    root.need(DesktopScenes.scenes.length === (root.mode === "partial" ? 1 : 0) && DesktopScenes.omitted === (root.mode === "partial" ? 1 : 0), "what can be read");
                    if (root.mode === "partial")
                        DesktopScenes.adopt();
                    else
                        root.done();
                } else if (root.need(DesktopScenes.state === "ok" && DesktopScenes.rename("scene-aaaa1", "y"), "goes on with what was read")) {
                    root.done();
                }
            } else if (root.mode === "readonly") {
                if (root.step++ === 0)
                    DesktopScenes.save("x");
                else if (root.need(DesktopScenes.state === "failed" && DesktopScenes.error !== "", `no space: ${DesktopScenes.state}`))
                    root.done();
            } else if (root.step < root.steps.length) {
                root.steps[root.step]();
                root.step++;
            }
        }
    }
}
'''

with tempfile.TemporaryDirectory(prefix="cortetsu-scenes-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "shell.qml").write_text(SHELL)
    # Named monitors: a monitor without a name has no preferences of its own.
    (folder / "screens.json").write_text(json.dumps({"synchronousWindowSystemEvents": False, "windowFrameMargins": False, "screens": [
        {"name": "eDP-1", "x": 0, "y": 0, "width": 1536, "height": 864, "logicalDpi": 96, "logicalBaseDpi": 96, "dpr": 1},
        {"name": "HDMI-A-1", "x": 1536, "y": 0, "width": 1920, "height": 1080, "logicalDpi": 96, "logicalBaseDpi": 96, "dpr": 1}]}))
    (folder / "services/Weather.qml").write_text('pragma Singleton\nimport QtQuick\nQtObject {\n property var cc: null\n property string icon: ""\n property string temp: ""\n property string description: ""\n property string city: ""\n property bool available: true\n property var hourlyForecast: []\n}\n')

    def run(mode: str, scenes: str | None = None) -> tuple[str, Path]:
        home = folder / f"home-{mode}"
        config = home / ".config/cortetsu"
        config.mkdir(parents=True)
        (home / "run").mkdir(mode=0o700)
        (config / "preferences.json").write_text('{"schema":1,"desktopWidgets":[]}')
        if scenes is not None:
            (config / "scenes.json").write_text(scenes)
        env = {**os.environ, "QT_QPA_PLATFORM": f"offscreen:configfile={folder}/screens.json", "HOME": str(home), "SCENE_MODE": mode,
               "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(home / ".local/state"),
               "XDG_CACHE_HOME": str(home / ".cache"), "XDG_RUNTIME_DIR": str(home / "run")}
        for key in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"):
            env.pop(key, None)
        if mode == "denied":
            (config / "scenes.json").chmod(0)
        if mode == "readonly":
            config.chmod(0o500)
        proc = subprocess.Popen(["quickshell", "-p", str(folder / "shell.qml"), "--no-color"], env=env, text=True,
                                stdout=subprocess.PIPE, stderr=subprocess.STDOUT)
        if mode == "cut":
            seen = []
            for line in proc.stdout:
                seen.append(line)
                if "SCENES_CUT" in line or "SCENES_FAIL" in line:
                    proc.kill()
                    break
            output = "".join(seen)
            proc.wait(timeout=10)
        else:
            output = proc.communicate(timeout=30)[0]
        config.chmod(0o700)
        assert "SCENES_FAIL" not in output and ("SCENES_OK" in output or mode == "cut" and "SCENES_CUT" in output), output[-4000:]
        for forbidden in ("TypeError", "ReferenceError", "is not a type", "Binding loop", "Unable to assign"):
            for line in output.splitlines():
                # Services that need the real session complain; scenes must not.
                assert forbidden not in line or not any(name in line for name in ("Scene", "DesktopWidgets", "Screens")), line
        return output, config

    _, config = run("full")
    saved = json.loads((config / "scenes.json").read_text())
    assert saved["schema"] == 1 and len(saved["scenes"]) == 2 and "privado" not in json.dumps(saved), saved
    _, config = run("cut")
    left = json.loads((config / "preferences.json").read_text())["desktopWidgets"]
    assert [item["type"] for item in left] == ["clock", "note", "memory"] and not any(item.get("hidden") for item in left), left
    newer = '{"schema":7,"scenes":[{"x":1}]}'
    _, config = run("future", newer)
    assert (config / "scenes.json").read_text() == newer
    half = '{"schema":1,"scenes":[{"sch'
    _, config = run("broken", half)
    assert (config / "scenes.json").read_text() == half
    _, config = run("empty", "")
    assert (config / "scenes.json").read_bytes() == b""
    scene = {"schema": 1, "id": "scene-aaaa1", "label": "Casa", "theme": "", "missingOutput": "keep-template",
             "outputs": [{"role": "internal", "widgets": [], "hub": {"order": ["core", "apps", "system"], "hidden": []}}]}
    torn = json.dumps({"schema": 1, "scenes": [None, scene]})
    _, config = run("partial", torn)
    assert [path.read_text() for path in config.glob("scenes.original-*.json")] == [torn], "the original stays beside"
    assert [item["id"] for item in json.loads((config / "scenes.json").read_text())["scenes"]] == ["scene-aaaa1"]
    old = '{"schema":1,"scenes":[]}'
    if os.geteuid() != 0:
        _, config = run("denied", old)
        (config / "scenes.json").chmod(0o600)
        assert (config / "scenes.json").read_text() == old
        _, config = run("readonly", old)
        assert (config / "scenes.json").read_text() == old

print("PASS: a scene is tried in memory, given back, confirmed as one step and undone; newer, damaged and unwritable libraries are kept")
