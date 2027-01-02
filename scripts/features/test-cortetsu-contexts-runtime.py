#!/usr/bin/env python3
"""CortetsuContexts against the real CortetsuConfig, in Quickshell (offscreen).

Do not disturb, game mode, Orbital, the toaster and the automation
coordinator are doubles that record what they are asked: nothing reaches
the desktop. The power profile is a double too: the real one would reach
power-profiles-daemon over D-Bus.

Checks: activation writes through the owners; deactivation gives back only
what still holds the context's value; switching contexts with an
asynchronous setting (do not disturb) re-applies it; a domain owned by the
coordinator is left alone and said; and a new process keeps the context
active and restores Orbital's hold from contexts.json.
"""
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

DOUBLES = {
    # As PipeWire: the default changes when it is answered, not when asked.
    # The change ends when `slow` lets it, as the two files of the real one.
    "DesktopScenes.qml": '''pragma Singleton
import Quickshell
Singleton {
    property var lastApplied: null
    property string applied: ""
    property int undone: 0
    property string state: "ok"
    property string reason: ""
    property bool busy: false
    property bool slow: false
    property bool works: true
    property int made: 0
    property var end: null
    property string log: ""
    signal finished(int number, bool ok, string reason)
    function find(id: string): var { return { id }; }
    property string blocked: ""
    property string blockedText: ""
    function lookBack(): void {}
    function prepare(id: string): var { return { reason: state === "loading" ? "loading" : reason }; }
    function holds(step: var): bool { return lastApplied ? lastApplied.at === step.at : applied === step.id; }
    function run(what: string, done: var): bool {
        if (busy) return false;
        busy = true; log += what + " ";
        end = () => { const ok = works; busy = false; end = null; if (ok) done(); finished(0, ok, ok ? "" : "prefs"); };
        if (!slow) end();
        return true;
    }
    function applyNow(id: string): bool { return !reason && run(`+${id.slice(-1)}`, () => { lastApplied = { id, at: ++made, widgets: [], hub: [] }; applied = id; }); }
    function takeBack(step: var): bool { return !blocked && run(`-${step.id.slice(-1)}`, () => { undone++; lastApplied = null; applied = ""; }); }
}
''',
    "CortetsuPower.qml": 'pragma Singleton\nimport Quickshell\nSingleton { property bool onBattery: false; property string profile: "balanced"\n'
                        '    function setProfile(name: string): void { profile = name; } }\n',
    # setDnd is answered later by the helper: dnd does not change here.
    "Notifs.qml": 'pragma Singleton\nimport Quickshell\nSingleton { property bool dnd: false; property var calls: []\n'
                  '    function setDnd(on: bool): void { calls = calls.concat(["dnd:" + on]); } }\n',
    "GameMode.qml": 'pragma Singleton\nimport Quickshell\nSingleton { property var desired: null; property bool enabled: false; property var calls: []\n'
                    '    function setEnabled(on: bool): void { desired = on; calls = calls.concat(["game:" + on]); } }\n',
    # Bound as the real Orbital binds it: the context owns the hold.
    "Orbital.qml": 'pragma Singleton\nimport Quickshell\nSingleton { readonly property bool hold: CortetsuContexts.orbitalHold }\n',
    "CortetsuToaster.qml": 'pragma Singleton\nimport Quickshell\nSingleton { property var toasts: []\n'
                           '    function toast(title, message, icon, type = 0) { toasts = toasts.concat([message]); } }\n',
    "ShellState.qml": 'pragma Singleton\nimport Quickshell\nSingleton { property var owned: []\n'
                      '    property var shellRoot: ({ policyBridge: { activation: domain => ({ enabled: owned.includes(domain) }) } }) }\n',
}

AUDIO = """pragma Singleton
import Quickshell
Singleton {
    readonly property var sinks: [{ name: "x" }, { name: "y" }, { name: "z" }]
    property var sink: sinks[0]
    property var asked: sinks[0]
    property int calls: 0
    function setAudioSink(node: var): void { asked = node; calls++; }
}
"""

SHELL = """import QtQuick
import Quickshell
import "modules"
import "services"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    property string exportPath: ""
    readonly property string scenario: Quickshell.env("CONTEXTS_SCENARIO")
    function verify(value, reason) { if (!value) console.log("CONTEXTS_FAIL", reason); else checks++; }

    readonly property var first: [
        () => CortetsuConfig.loaded && CortetsuContexts.loaded,
        () => {
            verify(CortetsuContexts.activeId === "", "nothing active on a fresh state");
            verify(CortetsuContexts.activate("gaming"), "Gaming activates");
            verify(GameMode.calls.join() === "game:true", `game mode asked on (${GameMode.calls})`);
            verify(Notifs.calls.join() === "dnd:true", `do not disturb asked on (${Notifs.calls})`);
            verify(Orbital.hold === true, "animated wallpapers held");
            verify(CortetsuPower.profile === "performance", "performance with the charger");
            verify(CortetsuConfig.visualiserEnabled === false && CortetsuConfig.bottomHub.spacing === "compact"
                && CortetsuConfig.bottomHub.windowThumbnails === false, "the shell settings changed through CortetsuConfig");
            verify(CortetsuContexts.activeId === "gaming", "Gaming is the active context");
            // The user turns the visualiser back on while Gaming is active.
            CortetsuConfig.visualiserEnabled = true;
            Notifs.dnd = true; GameMode.enabled = true; GameMode.desired = null;
            CortetsuContexts.deactivate();
            verify(CortetsuConfig.visualiserEnabled === true, "a setting the user changed meanwhile stays the user's");
            verify(CortetsuConfig.bottomHub.spacing === "standard" && CortetsuConfig.bottomHub.windowThumbnails === true,
                "the rest comes back");
            verify(Orbital.hold === false, "the hold is released");
            verify(CortetsuPower.profile === "balanced", "the power profile comes back");
            verify(Notifs.calls[Notifs.calls.length - 1] === "dnd:false" && GameMode.calls[GameMode.calls.length - 1] === "game:false", "do not disturb and game mode asked off");
            return true;
        },
        () => {
            // On battery the profile is left alone, and asked for when the
            // charger is back and the AC service has set its own.
            CortetsuPower.onBattery = true; CortetsuPower.profile = "power-saver";
            CortetsuContexts.activate("gaming");
            CortetsuContexts.boost();
            verify(CortetsuPower.profile === "power-saver", "not on battery");
            CortetsuPower.onBattery = false; CortetsuPower.profile = "balanced";
            CortetsuContexts.boost();
            verify(CortetsuPower.profile === "performance", "with the charger back");
            CortetsuContexts.deactivate();
            verify(CortetsuPower.profile === "balanced", "and it comes back to what the AC service set");
            CortetsuContexts.boost();
            verify(CortetsuPower.profile === "balanced", "nothing is asked for without a context");
            return true;
        },
        () => {
            // Switching straight from Gaming to a context that also wants do
            // not disturb: the helper has not answered the "off" yet, and the
            // second context must still ask for "on".
            const copy = CortetsuContexts.duplicate("university");
            verify(copy.length > 0 && CortetsuContexts.setSetting(copy, "dnd", true), "an own context with do not disturb");
            Notifs.dnd = false; GameMode.enabled = false; Notifs.calls = [];
            CortetsuContexts.activate("gaming");
            Notifs.dnd = true;
            CortetsuContexts.activate(copy);
            verify(Notifs.calls.join() === "dnd:true,dnd:false,dnd:true", `the second context re-applies do not disturb (${Notifs.calls})`);
            verify(CortetsuContexts.activeId === copy, "the own context is active");
            // An edit to the active context applies at once and is undone with it.
            CortetsuContexts.setSetting(copy, "reducedMotion", true);
            verify(CortetsuConfig.reducedMotion === true, "editing the active context applies the edit");
            CortetsuContexts.setSetting(copy, "reducedMotion", undefined);
            verify(CortetsuConfig.reducedMotion === false, "dropping a setting from it gives the value back");
            CortetsuContexts.deactivate();
            root.exportPath = Quickshell.env("HOME") + "/exported-context.json";
            CortetsuContexts.exportTo(copy, root.exportPath);
            return true;
        },
        () => CortetsuContexts.notice.includes("exportado"),
        // The same export again: FileView writes nothing for identical text
        // and emits no saved, so the notice must not depend on it.
        () => { CortetsuContexts.notice = ""; CortetsuContexts.exportTo(CortetsuContexts.custom[0].id, root.exportPath); return true; },
        () => CortetsuContexts.notice.includes("exportado"),
        () => { CortetsuContexts.importFrom(root.exportPath); return true; },
        () => CortetsuContexts.custom.length === 2,
        () => {
            const [original, imported] = CortetsuContexts.custom;
            verify(imported.id !== original.id && imported.name === original.name, "the import is a new context with the same name");
            verify(JSON.stringify(imported.settings) === JSON.stringify(original.settings), "and the same settings");
            verify(CortetsuContexts.activeId === "", "importing does not activate it");
            CortetsuContexts.remove(imported.id);
            verify(CortetsuContexts.custom.length === 1, "an own context can be removed");
            return true;
        },
        () => {
            // The output and the scene of a context: leaving the second one goes
            // back to what there was before the first.
            const name = () => CortetsuAudio.sink.name;
            const answer = () => CortetsuAudio.sink = CortetsuAudio.asked;
            CortetsuAudio.sink = CortetsuAudio.sinks[0];
            const a = CortetsuContexts.duplicate("university"), b = CortetsuContexts.duplicate("university");
            CortetsuContexts.update(a, { output: "y", scene: "scene-aaaaaa" });
            CortetsuContexts.update(b, { output: "z" });
            CortetsuContexts.activate(a); answer();
            verify(name() === "y", `the context's output (${name()})`);
            CortetsuContexts.setSetting(a, "reducedMotion", true); answer();
            verify(name() === "y" && CortetsuContexts.record.output.before === "x", "editing it keeps what there was");
            const undone = DesktopScenes.undone;
            CortetsuContexts.activate(b); answer();
            verify(name() === "z" && CortetsuContexts.record.output.before === "x", `from one to the other (${JSON.stringify(CortetsuContexts.record.output)})`);
            verify(DesktopScenes.undone === undone + 1, "its scene goes with it");
            CortetsuContexts.deactivate(); answer();
            verify(name() === "x", `the first output is back (${name()})`);
            CortetsuContexts.activate(a); answer();
            const kept = DesktopScenes.undone;
            DesktopScenes.applyNow("scene-bbbbbb");
            CortetsuContexts.deactivate();
            verify(DesktopScenes.undone === kept, "a scene chosen by hand meanwhile stays");
            CortetsuContexts.remove(a); CortetsuContexts.remove(b);
            return true;
        },
        () => {
            // A scene that cannot be placed: nothing of the context moves.
            Notifs.dnd = false; Notifs.calls = []; GameMode.desired = null; GameMode.enabled = false;
            CortetsuAudio.sink = CortetsuAudio.asked = CortetsuAudio.sinks[0];
            DesktopScenes.lastApplied = null; DesktopScenes.applied = ""; DesktopScenes.log = "";
            const a = CortetsuContexts.duplicate("university"), b = CortetsuContexts.duplicate("university");
            CortetsuContexts.update(a, { name: "A", output: "y", scene: "scene-aaaaaa", settings: { dnd: true, reducedMotion: true, themeId: "raku" } });
            CortetsuContexts.update(b, { name: "B", scene: "scene-bbbbbb", settings: { powerProfile: "performance" } });
            const untouched = why => verify(!CortetsuConfig.reducedMotion && Notifs.calls.length === 0 && CortetsuAudio.asked.name === "x" && DesktopScenes.log === "", why);
            for (const reason of ["choose", "trial", "missing"]) {
                DesktopScenes.reason = reason;
                verify(!CortetsuContexts.activate(a) && CortetsuContexts.activeId === "" && CortetsuContexts.error !== "", `refused: ${reason}`);
                untouched(`${reason} moved something`);
            }
            DesktopScenes.reason = "";
            CortetsuContexts.activate("focus");
            DesktopScenes.reason = "choose"; Notifs.calls = [];
            verify(!CortetsuContexts.activate(a) && CortetsuContexts.activeId === "focus", "and the one there was stays");
            untouched("a refusal over another context moved something");
            DesktopScenes.reason = "";
            CortetsuContexts.deactivate();
            Notifs.calls = [];

            // By stages: the desktop first, the rest once it is on disk.
            DesktopScenes.slow = true;
            CortetsuContexts.activate(a);
            verify(CortetsuConfig.reducedMotion && CortetsuConfig.themeId === "raku", "the theme and what goes over it");
            verify(Notifs.calls.length === 0 && CortetsuAudio.asked.name === "x" && CortetsuContexts.situation() === "Pendiente de confirmación", "nothing else before the scene");
            DesktopScenes.end();
            verify(Notifs.calls.join() === "dnd:true" && CortetsuAudio.asked.name === "y", "then the rest");
            verify(CortetsuContexts.record.scene.id === "scene-aaaaaa" && CortetsuContexts.record.output.before === "x", "what is needed to go back is kept");
            Notifs.dnd = true; CortetsuAudio.sink = CortetsuAudio.asked;
            // A -> B -> A, faster than the disk.
            DesktopScenes.log = "";
            CortetsuContexts.activate(b); CortetsuContexts.activate(a);
            verify(CortetsuContexts.activeId === a, "the last one asked for");
            for (let i = 0; i < 6 && DesktopScenes.end; i++) DesktopScenes.end();
            verify(DesktopScenes.log === "-a +a " && DesktopScenes.applied === "scene-aaaaaa", `one scene at a time (${DesktopScenes.log})`);
            verify(CortetsuPower.profile === "balanced", "nothing of the one left behind");
            DesktopScenes.log = "";
            CortetsuContexts.activate(b); DesktopScenes.end(); CortetsuContexts.activate(a);
            for (let i = 0; i < 6 && DesktopScenes.end; i++) DesktopScenes.end();
            verify(DesktopScenes.log === "-a +b -b +a " && CortetsuContexts.record.scene?.id === "scene-aaaaaa", `one that arrives late is taken back (${DesktopScenes.log})`);
            CortetsuContexts.deactivate();
            while (DesktopScenes.end) DesktopScenes.end();
            verify(DesktopScenes.applied === "" && CortetsuContexts.record.scene === null, "and the scene goes with its context");

            // No room for the scene: the context is not left half done.
            Notifs.dnd = false; Notifs.calls = []; CortetsuAudio.sink = CortetsuAudio.asked = CortetsuAudio.sinks[0];
            DesktopScenes.works = false;
            const theme = CortetsuConfig.themeId;
            CortetsuContexts.activate(a); DesktopScenes.end();
            verify(CortetsuContexts.activeId === "" && !CortetsuConfig.reducedMotion && CortetsuConfig.themeId === theme && CortetsuContexts.error !== "", "what it had written goes back");
            verify(!Notifs.calls.includes("dnd:true") && CortetsuAudio.asked.name === "x", "and no output nor silence was asked for");
            DesktopScenes.works = true; DesktopScenes.slow = false;

            // Before the scenes have been read, it waits for them.
            DesktopScenes.state = "loading";
            verify(CortetsuContexts.activate(a) && CortetsuContexts.activeId === "", "it waits");
            DesktopScenes.state = "ok";
            verify(CortetsuContexts.activeId === a, "and goes on");
            Notifs.calls = [];
            CortetsuContexts.deactivate();
            verify(Notifs.calls.join() === "dnd:false", "what was asked for and not answered is given back too");

            // An output that is not here is said, and can be asked for again.
            const toasts = CortetsuToaster.toasts.length;
            CortetsuAudio.sink = CortetsuAudio.asked = CortetsuAudio.sinks[0];
            CortetsuContexts.update(b, { scene: "", output: "gone", settings: { reducedMotion: true } });
            CortetsuContexts.activate(b);
            verify(CortetsuAudio.asked.name === "x" && CortetsuContexts.failures.join() === "output" && CortetsuContexts.notice.includes("no está conectada"), "the output there is stays");
            verify(CortetsuToaster.toasts.length === toasts + 1, "one notice");
            CortetsuConfig.reducedMotion = false;
            CortetsuContexts.deactivate();
            verify(CortetsuContexts.notice.includes("Se queda lo que cambiaste"), CortetsuContexts.notice);
            CortetsuContexts.remove(a); CortetsuContexts.remove(b);
            verify(DecisionLog.exportText().search(/gone|\"y\"/) < 0, "no name of a device in the record");
            return true;
        },
        () => {
            // The coordinator owns game mode: Gaming leaves it and says so,
            // before activating too.
            ShellState.owned = ["gamemode"];
            ShellState.shellRoot = ({ policyBridge: { activation: domain => ({ enabled: ShellState.owned.includes(domain) }) } });
            verify(CortetsuContexts.ownedByAutomation("gameMode") && !CortetsuContexts.ownedByAutomation("dnd"),
                "the page can tell beforehand what the coordinator keeps");
            GameMode.calls = [];
            CortetsuContexts.activate("gaming");
            verify(GameMode.calls.length === 0, "game mode is the coordinator's");
            verify(CortetsuContexts.skipped.includes("gameMode") && CortetsuContexts.notice.includes("Modo juego"),
                `the notice names what was left (${CortetsuContexts.notice})`);
            ShellState.owned = [];
            return true;
        },
        () => CortetsuConfig.saveState === "saved",
        () => { console.log("CONTEXTS_PASS", root.checks); Qt.quit(); return true; }
    ]

    // Only Orbital is touched, as the wallpaper touches it at start-up: the
    // hold must come back without any surface creating CortetsuContexts.
    readonly property var startup: [
        () => Orbital.hold === true,
        () => { console.log("CONTEXTS_PASS", root.checks); Qt.quit(); return true; }
    ]

    readonly property var restart: [
        () => CortetsuConfig.loaded && CortetsuContexts.loaded,
        () => {
            verify(CortetsuContexts.activeId === "gaming", "a new process keeps Gaming active");
            verify(Orbital.hold === true, "and holds animated wallpapers again");
            verify(CortetsuContexts.custom.length === 1, "the own context survives");
            // What the first process did to the desktop and to the sound.
            DesktopScenes.applied = "scene-cccccc";
            CortetsuAudio.sink = Quickshell.env("CONTEXTS_SINK") === "y" ? CortetsuAudio.sinks[1] : CortetsuAudio.sinks[2];
            CortetsuContexts.deactivate();
            verify(DesktopScenes.log === "-c ", "its scene goes back after a restart");
            verify(CortetsuAudio.calls === (CortetsuAudio.sink.name === "z" ? 1 : 0), "its output too, unless somebody chose another");
            verify(CortetsuContexts.activeId === "" && Orbital.hold === false, "and can still be deactivated");
            console.log("CONTEXTS_PASS", root.checks); Qt.quit(); return true;
        }
    ]

    readonly property var automatic: [
        () => CortetsuConfig.loaded && CortetsuContexts.loaded,
        () => {
            ShellState.owned = ["power"];
            ShellState.shellRoot = ({ policyBridge: { activation: domain => ({ enabled: ShellState.owned.includes(domain) }) } });
            CortetsuPower.onBattery = true;
            CortetsuContexts.configureAutomation({ battery: true });
            CortetsuContexts.activate("battery");
            verify(CortetsuContexts.manualOverride && Orbital.hold, "a manual profile owns the current choice");
            CortetsuContexts.resumeAutomation();
            return true;
        },
        () => CortetsuContexts.automaticActive,
        () => {
            verify(CortetsuContexts.activeId === "battery" && Orbital.hold, "the matching automatic rule adopts the manual settings");
            CortetsuPower.onBattery = false;
            return true;
        },
        () => CortetsuContexts.activeId === "",
        () => {
            verify(!Orbital.hold && !CortetsuContexts.manualOverride, "leaving the automatic profile restores its previous settings");
            console.log("CONTEXTS_PASS", root.checks);
            Qt.quit();
            return true;
        }
    ]

    Timer {
        interval: 50; repeat: true; running: true
        onTriggered: {
            const steps = root.scenario === "restart" ? root.restart : root.scenario === "startup" ? root.startup : root.scenario === "automatic" ? root.automatic : root.first;
            try { if (steps[root.step]()) root.step++; }
            catch (error) { console.log("CONTEXTS_FAIL", error); Qt.quit(); }
        }
    }
    // Dozens of writes, each one waited for: a slow disk takes 40 s.
    Timer { interval: 55000; running: true; onTriggered: { console.log("CONTEXTS_FAIL timeout at", root.step); Qt.quit(); } }
}
"""


def run(folder: Path, home: Path, scenario: str) -> str:
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home),
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(home / ".local/state"),
           "XDG_CACHE_HOME": str(home / ".cache"), "CONTEXTS_SCENARIO": scenario}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=60)
    return result.stdout + result.stderr


with tempfile.TemporaryDirectory(prefix="cortetsu-contexts-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "modules/CortetsuAudio.qml").write_text(AUDIO)
    for name, text in DOUBLES.items():
        (folder / "services" / name).write_text(text)
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    (home / ".config/cortetsu").mkdir(parents=True)
    (home / ".local/state/cortetsu").mkdir(parents=True)
    (home / ".config/cortetsu/preferences.json").write_text(json.dumps({"schema": 1, "visualiserEnabled": True}))

    output = run(folder, home, "first")
    assert "CONTEXTS_PASS" in output and "CONTEXTS_FAIL" not in output, output
    state = json.loads((home / ".local/state/cortetsu/contexts.json").read_text())
    assert state["active"] == "gaming" and state["applied"].get("orbitalHold") is True, state
    assert "gameMode" in state["skipped"], state

    started = run(folder, home, "startup")
    assert "CONTEXTS_PASS" in started and "CONTEXTS_FAIL" not in started, started

    # A scene and an output chosen by the context that was active.
    kept = home / ".local/state/cortetsu/contexts.json"
    state = json.loads(kept.read_text())
    state |= {"scene": {"id": "scene-cccccc", "label": "C", "widgets": [], "hub": []}, "output": {"before": "x", "after": "z"}}
    kept.write_text(json.dumps(state))
    os.environ["CONTEXTS_SINK"] = "y"
    other = run(folder, home, "restart")
    assert "CONTEXTS_PASS" in other and "CONTEXTS_FAIL" not in other, other
    kept.write_text(json.dumps(state))
    del os.environ["CONTEXTS_SINK"]
    restarted = run(folder, home, "restart")
    assert "CONTEXTS_PASS" in restarted and "CONTEXTS_FAIL" not in restarted, restarted
    automatic = run(folder, home, "automatic")
    assert "CONTEXTS_PASS 3" in automatic and "CONTEXTS_FAIL" not in automatic, automatic
    for text in (output, restarted, automatic):
        for marker in ("TypeError", "ReferenceError", "is not a type", "Binding loop"):
            assert marker not in text, text

print("PASS: contexts write through their owners, give back only what is still theirs, re-apply asynchronous settings on a switch, leave the coordinator's domains alone and survive a restart")
