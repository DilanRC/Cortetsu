#!/usr/bin/env python3
"""What a context does and what its file says, told apart (7.2 F05, A72-07).

The real CortetsuContexts over doubles that count what they are asked. The
disk refuses the first write, the one in the middle and the last; the sound
server answers before and after; the shell is killed halfway. What takes a
change back is on disk before the change, and writing it again does nothing
else.
"""
import json
import os
import re
import shutil
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

HERE = Path(__file__).resolve().parent
ROOT = HERE.parents[1] / "cortetsu"
AS_OWNER = ["setpriv", "--bounding-set=-dac_override,-dac_read_search"] if os.geteuid() == 0 else []
# The same doubles as the test of the contexts, read from there so that they are one.
text = (HERE / "test-cortetsu-contexts-runtime.py").read_text()
shared: dict = {}
exec(text[text.index("DOUBLES = {"):text.index('SHELL = """')], shared)

SHELL = r'''import QtQuick
import Quickshell
import Quickshell.Io
import "modules"
import "services"

ShellRoot {
    id: root
    property int step: 0
    property int checks: 0
    property int ticks: 0
    readonly property var c: CortetsuContexts
    function verify(value, reason) { if (!value) console.log("DURABLE_FAIL", root.step, reason); else checks++; }
    function disk(): var { return JSON.parse(look.fresh()); }
    FileView {
        id: look
        path: CortetsuContexts.statePath
        preload: false
        blockAllReads: true
        function fresh(): string { reload(); return text(); }
    }
    // Every effect there is, in one line.
    function effects(): string {
        return [Notifs.calls.length, GameMode.calls.length, CortetsuAudio.calls, DesktopScenes.log, CortetsuPower.profile, CortetsuConfig.themeId, CortetsuConfig.reducedMotion, CortetsuToaster.toasts.length].join("|");
    }
    function sh(command: string): void { outside.command = ["sh", "-c", command, "sh", CortetsuContexts.statePath]; outside.running = true; }
    Process { id: outside }
    function full(): void { sh('chmod 500 "$(dirname "$1")"'); }
    function room(): void { sh('chmod 700 "$(dirname "$1")"'); }
    property string a: ""
    property string b: ""
    property string was: ""
    property var start: null

    readonly property var live: [
        () => CortetsuConfig.loaded && c.loaded,
        () => {
            a = c.duplicate("university"); b = c.duplicate("university");
            c.update(a, { name: "A", output: "y", scene: "scene-aaaaaa", settings: { dnd: true, reducedMotion: true } });
            c.update(b, { name: "B", output: "z", scene: "", settings: { powerProfile: "performance" } });
            return true;
        },
        // The first write makes the file: until then there is nothing to read.
        () => !c.unsaved && look.fresh() !== "" && disk().custom.length === 2,
        // The first write of an activation: nothing of it happens.
        () => { full(); return true; },
        () => !outside.running,
        () => {
            was = effects().replace(/\d+$/, "");
            verify(!c.activate(a) && c.activeId === "" && c.error.includes("No se cambió nada"), c.error);
            verify(effects().replace(/\d+$/, "") === was, "refused and moved something");
            verify(!c.unsaved, "there is nothing to save either");
            room(); return true;
        },
        () => !outside.running,
        () => {
            DesktopScenes.slow = true;
            verify(c.activate(a) && disk().active === a && disk().going === a && "dnd" in disk().restore, "the way back is there before the scene");
            verify(c.standing("dnd") === "unapplied" && c.standing("reducedMotion") === "applied", "each one by itself");
            DesktopScenes.end();
            verify(disk().output.before === "x" && CortetsuAudio.calls === 1, "the output's before asking for it");
            Notifs.dnd = true;
            return true;
        },
        () => disk().scene && disk().going === "",
        // Leaving A for B without room: A stays whole.
        () => { full(); return true; },
        () => !outside.running,
        () => {
            was = effects().replace(/\d+$/, "");
            verify(!c.activate(b) && c.activeId === a && c.record.scene !== null && c.record.output.after === "y", "A was let go of");
            verify(effects().replace(/\d+$/, "") === was, "A or B moved something");
            // Before the answer of the sound: still asked for. After: applied.
            verify(c.standing("output") !== "applied", "not answered yet");
            CortetsuAudio.sink = CortetsuAudio.asked;
            verify(c.standing("output") === "applied" && !c.unsaved, "answered");
            // Leaving does not need the disk. It is said, and saved twice more in vain.
            c.deactivate();
            while (DesktopScenes.end) DesktopScenes.end();
            CortetsuAudio.sink = CortetsuAudio.asked;
            return true;
        },
        () => c.unsaved && !c.saving,
        () => { was = effects(); c.saveAgain(); return true; },
        () => c.unsaved && !c.saving,
        () => { c.saveAgain(); return true; },
        () => c.unsaved && !c.saving,
        () => {
            verify(effects() === was, `trying again did something: ${was} -> ${effects()}`);
            verify(disk().active === a, "the file says how it was");
            room(); return true;
        },
        () => !outside.running,
        () => { c.saveAgain(); return true; },
        () => !c.unsaved && !c.saving,
        () => {
            verify(effects() === was && disk().active === "" && disk().leaving === null, `once there is room only the file changes: ${JSON.stringify(disk().leaving)}`);
            // The last write of an activation: it is on, and not written down.
            DesktopScenes.slow = true; Notifs.dnd = false;
            c.activate(a); full(); return true;
        },
        () => !outside.running,
        () => {
            DesktopScenes.end();
            verify(c.activeId === a && CortetsuAudio.asked.name === "x" && c.failures.includes("output"), "an output with no way back is not asked for");
            return true;
        },
        () => c.unsaved && !c.saving,
        () => {
            Notifs.dnd = true;
            verify(c.standing("scene") === "unsaved" && c.standing("dnd") === "unsaved" && c.standing("output") === "unapplied", `said one by one: ${c.standing("scene")} ${c.standing("dnd")} ${c.standing("output")}`);
            verify(disk().going === a, "the file knows it was halfway");
            CortetsuConfig.reducedMotion = false;
            verify(c.standing("reducedMotion") === "conflict", "changed by hand");
            was = effects(); room(); return true;
        },
        () => !outside.running,
        () => { c.saveAgain(); return true; },
        () => !c.unsaved && !c.saving,
        () => { verify(effects() === was && disk().scene.id === "scene-aaaaaa", "saved, and nothing done again"); c.retry("output"); verify(CortetsuAudio.asked.name === "y" && disk().output.before === "x", "asked for once there is a way back"); return true; },
        // Somebody writes the file: it is not lost without asking.
        () => { sh('printf "{\\"version\\":1,\\"mine\\":1}" > "$1"'); return true; },
        () => !outside.running,
        () => { c.configureAutomation({ battery: false, steamIds: ["10"] }); return true; },
        () => c.unsaved,
        () => { verify(c.changedOutside && disk().mine === 1, "written over"); was = effects(); c.saveAgain(); return true; },
        () => !c.unsaved && !c.saving,
        () => { verify(disk().active === a && effects() === was, "then it is"); return true; },
        // The scene cannot go back: it is still owed, said once, and whoever comes without one does not wait.
        () => {
            verify(c.record.scene !== null && DesktopScenes.applied !== "", "a scene to take back");
            DesktopScenes.slow = false; DesktopScenes.blocked = "intent"; DesktopScenes.blockedText = "BLOCKED";
            c.deactivate();
            verify(c.activate(b) && c.activeId === b, c.error);
            verify(CortetsuToaster.toasts.filter(said => said.includes("BLOCKED")).length === 1, JSON.stringify(CortetsuToaster.toasts));
            return true;
        },
        () => !c.unsaved && !c.saving,
        () => { verify(disk().leaving?.scene && DesktopScenes.applied !== "" && c.activeId === b, "the scene was forgotten"); DesktopScenes.blocked = ""; return true; },
        () => DesktopScenes.applied === "",
        () => { verify(c.record.leaving?.scene == null && c.activeId === b, "given back once it can be"); c.deactivate(); return true; },
        () => !c.unsaved && !c.saving,
        // Changed by somebody with none on: an activation says so, and there is a way out.
        () => { sh('printf "{\\"version\\":1,\\"mine\\":2}" > "$1"'); return true; },
        () => !outside.running,
        () => { verify(!c.activate(a) && c.unsaved && c.changedOutside && disk().mine === 2, "refused with no way out"); c.saveAgain(); return true; },
        () => !c.unsaved && !c.saving,
        () => { verify(c.activate(a), c.error); console.log("DURABLE_PASS", checks); Qt.quit(); return true; }
    ]

    // Killed with the scene under way and nothing after it asked for.
    readonly property var cut: [
        () => CortetsuConfig.loaded && c.loaded,
        () => {
            a = c.duplicate("university");
            c.update(a, { name: "A", output: "y", scene: "scene-aaaaaa", settings: { dnd: true, reducedMotion: true } });
            DesktopScenes.slow = true;
            c.activate(a);
            return true;
        },
        () => CortetsuConfig.saveState === "saved",
        () => { console.log("DURABLE_PASS", checks); Quickshell.execDetached(["kill", "-9", String(Quickshell.processId)]); return true; }
    ]
    readonly property var after: [
        () => CortetsuConfig.loaded && c.loaded,
        () => { DesktopScenes.lastApplied = Quickshell.env("DURABLE_SCENE") ? { id: "scene-aaaaaa", label: "A", at: 1, widgets: [], hub: [] } : null; DesktopScenes.applied = DesktopScenes.lastApplied?.id ?? ""; return true; },
        () => c.record.going === "",
        () => {
            const scene = !!Quickshell.env("DURABLE_SCENE");
            verify(Notifs.calls.length === 0 && CortetsuAudio.calls === 0 && DesktopScenes.log === "", "nothing is done again by itself");
            verify(c.situation() === "Aplicado en parte", c.situation());
            verify(c.failures.slice().sort().join() === (scene ? "dnd,output" : "dnd,output,scene"), c.failures);
            verify((c.record.scene !== null) === scene, "the scene that did get there is the context's");
            for (const key of c.failures.slice()) c.retry(key);
            verify(Notifs.calls.join() === "dnd:true" && CortetsuAudio.calls === 1 && DesktopScenes.log === (scene ? "" : "+a "), "asked for, once each");
            Notifs.dnd = true; CortetsuAudio.sink = CortetsuAudio.asked;
            c.deactivate();
            verify(CortetsuAudio.asked.name === "x" && Notifs.calls.join() === "dnd:true,dnd:false" && !CortetsuConfig.reducedMotion && DesktopScenes.applied === "", "and all of it goes back");
            console.log("DURABLE_PASS", checks); Qt.quit(); return true;
        }
    ]
    // Killed between asking the sound to go back and its answer.
    readonly property var leaving: [
        () => CortetsuConfig.loaded && c.loaded,
        () => c.record.leaving === null || CortetsuAudio.calls > 0,
        () => {
            // Still where the context put it: asked back. Anywhere else, it is somebody's.
            verify(CortetsuAudio.calls === (Quickshell.env("DURABLE_SINK") === "1" ? 1 : 0), CortetsuAudio.calls);
            CortetsuAudio.sink = CortetsuAudio.asked.name === "x" && CortetsuAudio.calls ? CortetsuAudio.asked : CortetsuAudio.sink;
            verify(c.record.leaving === null, "over");
            console.log("DURABLE_PASS", checks); Qt.quit(); return true;
        }
    ]
    Timer {
        interval: 30; repeat: true; running: true
        onTriggered: {
            const steps = root[Quickshell.env("DURABLE_DO")];
            try { if (root.step < steps.length && steps[root.step]()) root.step++; }
            catch (error) { console.log("DURABLE_FAIL", root.step, error); Qt.quit(); }
        }
    }
    Timer { interval: 20000; running: true; onTriggered: { console.log("DURABLE_FAIL timeout at", root.step, JSON.stringify(c.record)); Qt.quit(); } }
}
'''

with tempfile.TemporaryDirectory(prefix="ct-durable-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "modules/CortetsuAudio.qml").write_text(shared["AUDIO"].replace("sink: sinks[0]", 'sink: sinks[Number(Quickshell.env("DURABLE_SINK") || 0)]', 1))
    for name, double in shared["DOUBLES"].items():
        if name == "DesktopScenes.qml":
            double = double.replace("property var lastApplied: null", "property var lastApplied: null\n    property var outcome: null\n    readonly property var library: ({ local: { applied: { id: applied } } })")
        (folder / "services" / name).write_text(double)
    (folder / "shell.qml").write_text(SHELL)

    def run(home: Path, what: str, **more) -> None:
        (home / ".config/cortetsu").mkdir(parents=True, exist_ok=True)
        (home / ".local/state/cortetsu").mkdir(parents=True, exist_ok=True)
        (home / "run").mkdir(mode=0o700, exist_ok=True)
        env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home), "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(home / ".local/state"),
               "XDG_CACHE_HOME": str(home / ".cache"), "XDG_RUNTIME_DIR": str(home / "run"), "DURABLE_DO": what, "QS_DISABLE_CRASH_HANDLER": "1", **more}
        for key in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"):
            env.pop(key, None)
        done = subprocess.run([*AS_OWNER, "quickshell", "-p", str(folder / "shell.qml"), "--no-color"], env=env, capture_output=True, text=True, timeout=40)
        output = done.stdout + done.stderr
        assert re.search(r"DURABLE_PASS \d", output) and "DURABLE_FAIL" not in output, (what, more, output[-3000:])
        assert not re.search(r"(Type|Reference)Error|Binding loop", output), output[-3000:]

    def live() -> None:
        home = folder / "live"
        try:
            run(home, "live")
        finally:
            (home / ".local/state/cortetsu").chmod(0o700)

    def killed(scene: str) -> None:
        home = folder / f"cut{scene}"
        run(home, "cut")
        state = json.loads((home / ".local/state/cortetsu/contexts.json").read_text())
        assert state["going"] == state["active"] != "" and state["scene"] is None, state
        run(home, "after", DURABLE_SCENE=scene)

    def leaving(sink: str) -> None:
        home = folder / f"leaving{sink}"
        (home / ".local/state/cortetsu").mkdir(parents=True)
        (home / ".local/state/cortetsu/contexts.json").write_text(json.dumps({"version": 1, "active": "", "scene": None, "leaving": {"scene": None, "output": {"before": "x", "after": "y"}}}))
        run(home, "leaving", DURABLE_SINK=sink)

    with ThreadPoolExecutor(4) as pool:
        for job in [pool.submit(live), pool.submit(killed, ""), pool.submit(killed, "1"), *[pool.submit(leaving, sink) for sink in "012"]]:
            job.result()

print("PASS: a context says what it changed before changing it; with no room nothing moves, what did move is said to be unsaved, and saving it again does nothing else; a cut is told and undone whole")
