#!/usr/bin/env python3
"""Scenes on the real services: a trial lives in memory, Escape gives the desktop
back, confirming is one step that can be undone, and a file from a newer
version, a damaged one or a folder that cannot be written loses nothing."""
import json
import os
import shutil
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
# CI runs as root, which no permission stops: without these two it is an owner like any other.
AS_OWNER = ["setpriv", "--bounding-set=-dac_override,-dac_read_search"] if os.geteuid() == 0 else []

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
    readonly property var script: mode === "failing" ? failing : mode.startsWith("cut-") ? cuts : steps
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
            need(DesktopScenes.confirm() && !DesktopScenes.confirm(), "confirm, once");
            // Accepted is not done, and there is nothing to take back yet.
            need(DesktopScenes.busy && !DesktopScenes.canUndo && DesktopScenes.outcome === null, "it said done before it was");
            DesktopScenes.cancel();
            need(!DesktopScenes.previewing && list() === wanted, "confirming changed what was shown");
            // Somebody else's change meanwhile does not count as this one.
            CortetsuConfig.setWorkspacesShown(7);
        },
        () => {
            need(DesktopWidgets.historyIndex === 1, `confirming is ${DesktopWidgets.historyIndex} steps`);
            need(DesktopScenes.outcome?.ok && DesktopScenes.canUndo, `it did not end: ${JSON.stringify(DesktopScenes.outcome)}`);
            need(saved() === list(), "the scene was not saved");
            console.log("SCENES_STEP", JSON.stringify(DesktopScenes.lastApplied));
            need(DesktopScenes.undo() && !DesktopScenes.undo(), "undo");
            need(DesktopScenes.lastApplied !== null, "the step went before its undo was on disk");
        },
        () => {
            need(DesktopScenes.outcome.ok && list() === first, `undo: ${list()} / ${first}`);
            need(CortetsuConfig.forScreen(panel, "bottomHub.hidden") === "tray", "undo lost the Hub");
            need(!DesktopScenes.canUndo && !DesktopScenes.undo(), "undo twice");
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
            need(DesktopScenes.readImport(DesktopScenes.exportText(sceneId)) && DesktopScenes.scenes.length === 1 && DesktopScenes.describeImport().length > 0, "reading a file added it");
            need(DesktopScenes.acceptImport() !== "" && DesktopScenes.scenes.length === 2 && DesktopScenes.incoming === null, "import");
            need(DesktopScenes.rename(sceneId, "Casa") && DesktopScenes.find(sceneId).label === "Casa" && !DesktopScenes.rename(sceneId, " "), "rename");
        },
        () => { if (need(saved() === first, "undo was not saved")) done(); }
    ]

    // Without room, with the library changed by others, and an undo that fails twice.
    Process { id: shut; property bool closed: false; command: ["chmod", closed ? "500" : "700", `${Quickshell.env("XDG_CONFIG_HOME")}/cortetsu`] }
    function close(closed: bool): void { shut.closed = closed; shut.running = true; }
    FileView { id: foreign; path: `${Quickshell.env("XDG_CONFIG_HOME")}/cortetsu/scenes.json`; atomicWrites: true }
    readonly property var failing: [
        () => {
            const clock = DesktopWidgets.add("clock", monitor);
            sceneId = DesktopScenes.save("Trabajo");
            DesktopWidgets.update(clock, { cx: 0.9, cy: 0.9 });
            CortetsuConfig.save();
        },
        () => { first = list(); need(saved() === first, "start"); close(true); },
        () => need(DesktopScenes.applyNow(sceneId), "accepted"),
        () => {
            need(DesktopScenes.outcome && !DesktopScenes.outcome.ok && DesktopScenes.error !== "", `no room: ${JSON.stringify(DesktopScenes.outcome)}`);
            need(list() === first && !DesktopScenes.canUndo, "a scene that was not saved stays on screen");
            need(DesktopScenes.applyNow(sceneId), "it can be asked again");
        },
        () => { need(!DesktopScenes.outcome.ok && list() === first, "the same text again passed for saved"); close(false); },
        () => need(DesktopScenes.applyNow(sceneId), "with room"),
        () => { need(DesktopScenes.outcome.ok && saved() === list() && list() !== first, "with room it is saved"); before = list(); close(true); },
        () => DesktopScenes.undo(),
        () => { need(!DesktopScenes.outcome.ok && DesktopScenes.canUndo && list() === before, "a failed undo lost the step"); DesktopScenes.undo(); },
        () => { need(!DesktopScenes.outcome.ok && DesktopScenes.canUndo && list() === before, "or the second time"); close(false); },
        () => DesktopScenes.undo(),
        () => { need(DesktopScenes.outcome.ok && list() === first && saved() === first, "and then it is given back"); foreign.setText('{"schema":1,"scenes":[]}'); },
        () => need(DesktopScenes.applyNow(sceneId), "with the library changed outside"),
        () => {
            need(!DesktopScenes.outcome.ok && DesktopScenes.outcome.reason === "library" && list() === first && saved() === first, `half a scene: ${JSON.stringify(DesktopScenes.outcome)}`);
            need(DesktopScenes.state === "conflict", DesktopScenes.state);
            done();
        }
    ]
    // Started again after a cut: what the files say decides.
    readonly property var cuts: [
        () => {
            const side = mode.split("-")[2];
            need((DesktopScenes.recovery !== null) === (side === "mixed" || side === "kept"), `recovery: ${JSON.stringify(DesktopScenes.recovery)}`);
            need(DesktopScenes.canUndo === (side === "after"), "the way back after a cut");
            need(DesktopScenes.library.local.applied.id === (side === "after" ? "scene-aaaa1" : side === "before" ? "" : DesktopScenes.library.local.applied.id), "the library goes with the desktop");
            first = list();
            if (side === "mixed")
                need(DesktopScenes.giveBack(), "give back");
            else if (side === "after")
                need(DesktopScenes.undo(), "undo after a cut");
            else if (side === "kept")
                need(DesktopScenes.applyNow("scene-aaaa1"), "a scene while it waits for an answer");
        },
        () => {
            if (!mode.endsWith("kept"))
                return;
            need(DesktopScenes.recovery !== null && !DesktopScenes.busy, "the question went away on its own");
            DesktopScenes.keepCurrent();
        },
        () => { if (mode.endsWith("kept")) need(DesktopScenes.recovery === null && DesktopScenes.undo(), "left as it is, and undone"); },
        () => {
            need(DesktopScenes.recovery === null && !DesktopScenes.busy, "over");
            console.log("SCENES_LEFT", list(), CortetsuConfig.wallpaperList);
            done();
        }
    ]

    Timer {
        interval: 700; running: true; repeat: true
        onTriggered: {
            if (!CortetsuConfig.loaded || DesktopScenes.state === "loading")
                return;
            // A slow disk takes longer than a step. Without room a save stays pending for good.
            const room = root.mode !== "readonly" && (root.mode !== "failing" || root.step < 2);
            if (DesktopScenes.busy || CortetsuConfig.saveState === "saving" || room && CortetsuConfig.saveState === "pending")
                return;
            if (root.mode === "future") {
                root.need(DesktopScenes.state === "future" && DesktopScenes.save("x") === "", "a newer file was written over");
                root.done();
            } else if (["broken", "empty", "partial", "denied"].includes(root.mode)) {
                if (root.step++ === 0) {
                    root.need(DesktopScenes.state === root.mode && DesktopScenes.error !== "", `said ${DesktopScenes.state}`);
                    root.need(DesktopScenes.save("x") === "" && !DesktopScenes.rename("scene-aaaa1", "y"), "an ordinary change reached a file in doubt");
                    root.need(DesktopScenes.scenes.length === (root.mode === "partial" ? 1 : 0) && DesktopScenes.omitted === (root.mode === "partial" ? 1 : 0), "what can be read");
                    root.need((root.mode === "partial") === DesktopScenes.note.includes("1 enlace"), `the link that is lost is said: ${DesktopScenes.note}`);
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
            } else if (root.step < root.script.length) {
                root.script[root.step]();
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

    def run(mode: str, scenes: str | None = None, preferences: dict | None = None, step: dict | None = None) -> tuple[str, Path]:
        home = folder / f"home-{mode}"
        config = home / ".config/cortetsu"
        config.mkdir(parents=True)
        (home / "run").mkdir(mode=0o700)
        (config / "preferences.json").write_text(json.dumps({"schema": 1, "desktopWidgets": [], **(preferences or {})}))
        if step:
            (home / ".local/state/cortetsu").mkdir(parents=True)
            (home / ".local/state/cortetsu/scene-step.json").write_text(json.dumps(step))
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
        proc = subprocess.Popen([*AS_OWNER, "quickshell", "-p", str(folder / "shell.qml"), "--no-color"], env=env, text=True,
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
            try:
                output = proc.communicate(timeout=25)[0]
            except subprocess.TimeoutExpired:
                proc.kill()
                raise AssertionError(f"{mode} did not end:\n{proc.communicate()[0][-4000:]}") from None
        config.chmod(0o700)
        assert "SCENES_FAIL" not in output and ("SCENES_OK" in output or mode == "cut" and "SCENES_CUT" in output), output[-4000:]
        for forbidden in ("TypeError", "ReferenceError", "is not a type", "Binding loop", "Unable to assign"):
            for line in output.splitlines():
                # Services that need the real session complain; scenes must not.
                assert forbidden not in line or not any(name in line for name in ("Scene", "DesktopWidgets", "Screens")), line
        return output, config

    output, config = run("full")
    told = next(line for line in output.splitlines() if "SCENES_STEP" in line)
    step = json.loads(told[told.index("{"):])
    assert step["widgets"] and step["hub"] and "privado" not in told, told
    assert json.loads((config.parents[1] / ".local/state/cortetsu/scene-step.json").read_text()) == {}, "nothing is left to finish"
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
    # And a number where a monitor goes, beside what only another version knows.
    torn = json.dumps({"schema": 1, "scenes": [None, scene], "sync": {"a": [1]}, "local": {"roles": {"internal": 42}, "pins": ["x"]}})
    _, config = run("partial", torn)
    assert [path.read_text() for path in config.glob("scenes.original-*.json")] == [torn], "the original stays beside"
    assert [item["id"] for item in json.loads((config / "scenes.json").read_text())["scenes"]] == ["scene-aaaa1"]
    kept = json.loads((config / "scenes.json").read_text())
    assert (kept["sync"], kept["local"]["pins"], kept["local"]["roles"]) == ({"a": [1]}, ["x"], {}), "what this version does not know goes back with it"
    # The shell went away between the two writes, or before the first.
    step = {"id": "scene-aaaa1", "label": "Casa", "hub": [], "list": {"before": "", "after": "folder:mar"}, "widgets": [
        {"id": "a", "before": {"type": "note", "screen": "eDP-1", "cx": 0.5, "cy": 0.5, "size": "m"}, "after": {"type": "note", "screen": "eDP-1", "cx": 0.2, "cy": 0.2, "size": "m"}},
        {"id": "b", "before": None, "after": {"type": "cpu", "screen": "eDP-1", "cx": 0.9, "cy": 0.9, "size": "m"}}]}
    note = {"id": "a", "type": "note", "screen": "eDP-1", "size": "m", "text": "mío"}
    before = {"desktopWidgets": [{**note, "cx": 0.5, "cy": 0.5}], "wallpaperList": ""}
    after = {"desktopWidgets": [{**note, "cx": 0.2, "cy": 0.2}, {"id": "b", "type": "cpu", "screen": "eDP-1", "cx": 0.9, "cy": 0.9, "size": "m"}], "wallpaperList": "folder:mar"}
    mixed = {**after, "wallpaperList": "folder:luna"}

    def cut(kind: str, side: str) -> None:
        library = {"schema": 1, "scenes": [scene], "local": {"applied": {"id": "scene-aaaa1" if kind == "undo" else "", "missing": []}}}
        output, config = run(f"cut-{kind}-{side}", json.dumps(library), {"before": before, "after": after, "mixed": mixed}[side],
                             {"schema": 1, "number": 1, "when": 0, "kind": kind, "step": step})
        left = next(line for line in output.splitlines() if "SCENES_LEFT" in line)
        items = json.loads(left[left.index("["):left.rindex("]") + 1])
        assert [(i["id"], i["cx"], i.get("text")) for i in items] == [("a", 0.5, "mío")], left
        assert ("folder:luna" in left) == (side == "mixed"), "what somebody chose since stays"
        assert json.loads((config.parents[1] / ".local/state/cortetsu/scene-step.json").read_text()) == {}

    def kept() -> None:
        # «Dejarlo así» with the file already clean: what comes next still ends.
        run("cut-apply-kept", json.dumps({"schema": 1, "scenes": [scene]}), mixed, {"schema": 1, "number": 1, "when": 0, "kind": "apply", "step": step})

    jobs = [kept] + [lambda k=k, s=s: cut(k, s) for k in ("apply", "undo") for s in ("before", "after", "mixed")]
    if os.geteuid() != 0:
        jobs.append(lambda: run("failing"))
    with ThreadPoolExecutor(4) as pool:
        for job in [pool.submit(job) for job in jobs]:
            job.result()
    old = '{"schema":1,"scenes":[]}'
    if os.geteuid() != 0:
        _, config = run("denied", old)
        (config / "scenes.json").chmod(0o600)
        assert (config / "scenes.json").read_text() == old
        _, config = run("readonly", old)
        assert (config / "scenes.json").read_text() == old

print("PASS: a scene is tried in memory, given back, confirmed as one step once it is on disk and undone; a full disk, a cut or a change from outside leave no half scene; newer, damaged and unwritable libraries are kept")
