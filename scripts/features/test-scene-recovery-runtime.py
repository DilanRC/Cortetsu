#!/usr/bin/env python3
"""A change of scene that was cut, on the real services (7.2 F04, A72-01).

Every state the two files and scene-step.json can be left in, for putting a
scene and for taking it back: with the step 7.2 writes and with the one 7.1
did, with the library writable or not, and cut again during the repair. Each
case is started three times: the second and the third write nothing.
Then the same live: a scene that is there already, one that only changes its
name in the library, and a library that cannot be written.
"""
import json
import os
import shutil
import subprocess
import tempfile
from concurrent.futures import ThreadPoolExecutor
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
AS_OWNER = ["setpriv", "--bounding-set=-dac_override,-dac_read_search"] if os.geteuid() == 0 else []
SHELL = r'''import QtQuick
import Quickshell
import "modules"
import "services"

ShellRoot {
    id: root
    readonly property var todo: JSON.parse(Quickshell.env("SCENE_DO"))
    property int at: 0
    property int quiet: 0
    property var answers: []
    function said(): var {
        return { state: DesktopScenes.state, recovery: DesktopScenes.recovery !== null, unsaved: DesktopScenes.unsaved !== null, stuck: DesktopScenes.stuck, undo: DesktopScenes.canUndo,
            last: DesktopScenes.lastApplied?.id ?? "", applied: DesktopScenes.library.local.applied, roles: DesktopScenes.library.local.roles,
            x: DesktopWidgets.items.map(item => item.cx), outcome: DesktopScenes.outcome?.reason ?? null, ok: DesktopScenes.outcome?.ok ?? null, trial: DesktopScenes.previewing };
    }
    Connections {
        target: DesktopScenes
        // As a context does: in the same turn the library is there.
        function onStateChanged(): void {
            if (root.todo[0]?.[0] === "atOnce" && DesktopScenes.state !== "loading" && CortetsuConfig.loaded && root.at === 0) {
                root.at = 1;
                DesktopScenes.takeBack(root.todo[0][1]);
            }
        }
        // Cut in the middle of the repair.
        function onOpChanged(): void { if (Quickshell.env("SCENE_KILL") && DesktopScenes.op?.repair) Quickshell.execDetached(["kill", "-9", String(Quickshell.processId)]); }
    }
    Timer {
        interval: 50; repeat: true; running: true
        onTriggered: {
            const ready = CortetsuConfig.loaded && DesktopScenes.state !== "loading" && !DesktopScenes.busy && !DesktopScenes.canRecover && !DesktopScenes.intent.writing && CortetsuConfig.saveState !== "pending" && CortetsuConfig.saveState !== "saving";
            root.quiet = ready ? root.quiet + 1 : 0;
            if (root.quiet < 4)
                return;
            root.quiet = 0;
            if (root.at > 0 || root.todo.length === 0)
                root.answers = root.answers.concat([root.said()]);
            if (root.at === root.todo.length) {
                console.log("RECOVERY " + JSON.stringify(root.answers));
                Qt.quit();
                return;
            }
            const [what, ...args] = root.todo[root.at++];
            if (what === "move")
                DesktopWidgets.update("a", { cx: args[0], cy: args[0] });
            else
                DesktopScenes[what](...args);
        }
    }
    Timer { interval: 12000; running: true; onTriggered: { console.log("RECOVERY_TIMEOUT", root.at, JSON.stringify(root.said()), JSON.stringify(DesktopScenes.op)); Qt.quit(); } }
}
'''
GONE, KEPT = {"id": "", "missing": []}, None


def scene(name, cx):
    # A clock at a place of its own: offsets from the centre.
    return {"schema": 1, "id": f"scene-{name}", "label": name, "theme": "", "missingOutput": "keep-template",
            "outputs": [{"role": "internal", "hub": None, "widgets": [{"ref": "a", "type": "clock", "anchor": "middle-center", "offset": [cx, 0], "size": "m", "showDate": True}]}]}


with tempfile.TemporaryDirectory(prefix="ct-recover-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "shell.qml").write_text(SHELL)
    (folder / "screens.json").write_text(json.dumps({"synchronousWindowSystemEvents": False, "windowFrameMargins": False, "screens": [
        {"name": "eDP-1", "x": 0, "y": 0, "width": 1536, "height": 864, "logicalDpi": 96, "logicalBaseDpi": 96, "dpr": 1}]}))

    def start(home, todo=(), kill=False):
        env = {**os.environ, "QT_QPA_PLATFORM": f"offscreen:configfile={folder}/screens.json", "HOME": str(home), "SCENE_DO": json.dumps(todo), "QS_DISABLE_CRASH_HANDLER": "1",
               "XDG_CONFIG_HOME": str(home / ".config"), "XDG_STATE_HOME": str(home / ".local/state"), "XDG_CACHE_HOME": str(home / ".cache"), "XDG_RUNTIME_DIR": str(home / "run"),
               "SCENE_KILL": "1" if kill else "", "DBUS_SESSION_BUS_ADDRESS": "unix:path=/nonexistent", "PIPEWIRE_REMOTE": "none"}
        for key in ("WAYLAND_DISPLAY", "HYPRLAND_INSTANCE_SIGNATURE"):
            env.pop(key, None)
        run = subprocess.run([*AS_OWNER, "quickshell", "-p", str(folder / "shell.qml"), "--no-color"], env=env, text=True, capture_output=True, timeout=30)
        output = run.stdout + run.stderr
        lines = [line.split("RECOVERY ", 1)[1] for line in output.splitlines() if "RECOVERY [" in line]
        if kill and not lines:
            return None
        assert lines, output[-3000:]
        for line in output.splitlines():
            assert not ("TypeError" in line or "ReferenceError" in line), line
        return json.loads(lines[0])

    def make(name, where=0.5, applied=GONE, intent=None, library=None):
        home = folder / name
        config, state = home / ".config/cortetsu", home / ".local/state/cortetsu"
        config.mkdir(parents=True)
        state.mkdir(parents=True)
        (home / "run").mkdir(mode=0o700)
        (config / "preferences.json").write_text(json.dumps({"schema": 1, "desktopWidgets": [{"id": "a", "type": "clock", "screen": "eDP-1", "cx": where, "cy": 0.5, "size": "m", "showDate": True}]}))
        (config / "scenes.json").write_text(library or json.dumps({"schema": 1, "scenes": [scene("aaaa", 0), scene("bbbb", 200), scene("cccc", 300)], "local": {"roles": {"internal": "P"}, "applied": applied}}))
        if intent is not None:
            (state / "scene-step.json").write_text(intent if isinstance(intent, str) else json.dumps(intent))
        return home, config, state

    place = lambda x: {"type": "clock", "screen": "eDP-1", "cx": x, "cy": 0.5, "size": "m", "showDate": True}
    A, B = {"id": "scene-aaaa", "missing": []}, {"id": "scene-bbbb", "missing": []}

    def step(moves=True, link=True):
        return {"id": "scene-bbbb", "label": "bbbb", "hub": [], "widgets": [{"id": "a", "before": place(0.5), "after": place(0.7)}] if moves else [],
                **({"link": {"before": A, "after": B, "roles": {"external-1": "K"}}} if link else {})}

    def intent(kind, **more):
        return {"schema": 1, "number": 3, "when": 0, "kind": kind, "step": step(**more)}

    def files(config, state):
        return {path.name: (path.read_bytes(), path.stat().st_mtime_ns) for path in (config / "preferences.json", config / "scenes.json", state / "scene-step.json")}

    def cut(name, kind, where, applied, want, undo, asks=False, kill=False, **more):
        home, config, state = make(name, where, applied, intent(kind, **more))
        if kill:
            start(home, kill=True)
        first = start(home)[0]
        assert (first["recovery"], first["unsaved"], first["stuck"]) == (asks, False, ""), (name, first)
        assert first["applied"] == want and first["x"] == [where], (name, first)
        assert first["undo"] == undo or kill, (name, first)
        left = files(config, state)
        assert asks or left["scene-step.json"][0] == b"{}\n", (name, "the intention is closed, and only then")
        for turn in (2, 3):
            again = start(home)[0]
            assert again["applied"] == want and again["x"] == [where] and again["recovery"] == asks, (name, turn, again)
            now = files(config, state)
            assert {key: now[key] for key in ("preferences.json", "scenes.json")} == {key: left[key] for key in ("preferences.json", "scenes.json")}, (name, turn, "wrote again")
        if want == B and kind == "apply" and not kill and more.get("link", True):
            assert first["roles"].get("external-1") == "K" or applied == B, (name, first)

    C = {"id": "scene-cccc", "missing": []}
    jobs = [
        lambda: cut("apply-nothing-done", "apply", 0.5, A, A, False),
        lambda: cut("apply-prefs-done", "apply", 0.7, A, B, True),
        lambda: cut("apply-both-done", "apply", 0.7, B, B, True),
        lambda: cut("apply-prefs-done-cut-again", "apply", 0.7, A, B, True, kill=True),
        lambda: cut("apply-moved-since", "apply", 0.3, A, A, False, asks=True),
        lambda: cut("apply-library-of-others", "apply", 0.7, C, C, True),
        lambda: cut("apply-ahead", "apply", 0.5, B, B, False, asks=True),
        lambda: cut("apply-only-link", "apply", 0.5, A, B, True, moves=False),
        lambda: cut("apply-only-link-cut-again", "apply", 0.5, A, B, True, moves=False, kill=True),
        lambda: cut("undo-nothing-done", "undo", 0.7, B, B, True),
        lambda: cut("undo-prefs-done", "undo", 0.5, B, A, False),
        lambda: cut("undo-prefs-done-cut-again", "undo", 0.5, B, A, False, kill=True),
        lambda: cut("undo-both-done", "undo", 0.5, A, A, False),
        lambda: cut("undo-moved-since", "undo", 0.3, B, B, False, asks=True),
        # As 7.1 left them: it does not say what was linked.
        lambda: cut("old-apply-prefs-done", "apply", 0.7, A, B, True, link=False),
        lambda: cut("old-undo-prefs-done", "undo", 0.5, B, GONE, False, link=False),
        lambda: cut("old-only-link", "apply", 0.5, A, A, False, moves=False, link=False),
    ]

    def unreadable():
        for number, (text, said) in enumerate({"{": "damaged", '{"schema":1,"kind":"apply","step":{"id":7}}': "damaged", '{"schema":2,"op":[1]}': "future"}.items()):
            home, config, state = make(f"stuck-{number}", intent=text)
            turns = start(home, [["applyNow", "scene-bbbb"], ["preview", "scene-bbbb"], ["confirm"], ["cancel"]])
            assert all(turn["stuck"] == said and turn["applied"] == GONE for turn in turns), turns
            assert turns[2]["trial"] and turns[-1]["x"] == [0.5], turns
            assert (state / "scene-step.json").read_text() == text, "it was written over"
            turns = start(home, [["forgetStuck"], ["applyNow", "scene-bbbb"]])
            assert turns[0]["stuck"] == "" and turns[1]["ok"] and turns[1]["applied"]["id"] == "scene-bbbb", turns
    jobs.append(unreadable)

    def protected():
        # What the library says is whole but for one scene: nothing is put, what was put is taken back.
        half = json.dumps({"schema": 1, "scenes": [None, scene("aaaa", 0), scene("bbbb", 200)], "local": {"roles": {"internal": "P"}, "applied": B}})
        home, config, state = make("protected", 0.7, intent=intent("undo"), library=half)
        turn = start(home)[0]
        assert turn["undo"] and turn["applied"]["id"] == "scene-bbbb", turn
        (state / "scene-step.json").write_text(json.dumps(intent("undo")))
        turns = start(home, [["applyNow", "scene-aaaa"], ["undo"]])
        assert turns[0]["x"] == [0.7] and turns[0]["outcome"] in (None, ""), turns
        assert turns[1]["x"] == [0.5] and turns[1]["unsaved"] and (turns[1]["ok"], turns[1]["outcome"]) == (False, "pending"), turns
        assert (config / "scenes.json").read_text() == half
        # Twice more: it is still owed, and nobody forgot it.
        for _ in range(2):
            turn = start(home)[0]
            assert turn["unsaved"] and not turn["undo"] and json.loads((state / "scene-step.json").read_text())["kind"] == "undo", turn
        # Writable again: only what was missing is written.
        before = (config / "preferences.json").stat().st_mtime_ns
        turn = start(home, [["adopt"]])[0]
        assert not turn["unsaved"] and turn["applied"]["id"] == "scene-aaaa" and turn["x"] == [0.5], turn
        assert (config / "preferences.json").stat().st_mtime_ns == before and (state / "scene-step.json").read_text() == "{}\n"
    jobs.append(protected)

    def live():
        home, config, state = make("live")
        turns = start(home, [["applyNow", "scene-bbbb"], ["applyNow", "scene-bbbb"], ["move", 0.2], ["undo"]])
        put, again, moved, back = turns
        assert put["ok"] and put["undo"] and put["applied"]["id"] == "scene-bbbb" and put["x"] != [0.5], turns
        # There already: no step of its own, and the one there was still undoes it.
        assert (again["ok"], again["outcome"], again["last"], again["undo"], again["x"]) == (True, "already", "scene-bbbb", True, put["x"]), again
        # Moved by hand since: undoing leaves that.
        assert back["ok"] and back["x"] == [0.2] and back["applied"] == GONE, turns
        home, config, state = make("twins", library=json.dumps({"schema": 1, "scenes": [scene("aaaa", 0), {**scene("bbbb", 0)}]}))
        turns = start(home, [["applyNow", "scene-aaaa"], ["applyNow", "scene-bbbb"], ["undo"]])
        assert [turn["applied"]["id"] for turn in turns] == ["scene-aaaa", "scene-bbbb", "scene-aaaa"], turns
        assert turns[0]["x"] == turns[1]["x"] == turns[2]["x"] and not turns[2]["undo"], turns
    jobs.append(live)

    def asked_at_once():
        # Cut while it was taken back, and asked again before anybody looked at what was left.
        home, config, state = make("at-once", 0.7, B, intent("undo"))
        turn = start(home, [["atOnce", step()]])[0]
        assert turn["x"] == [0.5] and turn["applied"] == A and not turn["undo"], turn
        assert json.loads((state / "scene-step.json").read_text()) == {}
    jobs.append(asked_at_once)

    with ThreadPoolExecutor(5) as pool:
        for job in [pool.submit(job) for job in jobs]:
            job.result()

print(f"PASS: {len(jobs)} ways to be cut: both files end in agreement or the user is asked, a second cut changes nothing, and what the library lacks is said and written later")
