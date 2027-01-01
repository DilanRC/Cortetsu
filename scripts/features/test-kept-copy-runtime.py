#!/usr/bin/env python3
"""KeptCopy in Quickshell (offscreen): the private copy that gives back what an
older generation drops (A72-02).

It counts once it reads back; a folder that cannot be made, or takes no writes,
leaves it pending and the next try is of the current text only; its folder is
closed again if it was open; a damaged one and one of another user or machine
are never used and stay beside; one of 7.1, with no owner named, is used.
"""
import hashlib
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
# CI runs as root, which no permission stops: without these two it is an owner like any other.
AS_OWNER = ["setpriv", "--bounding-set=-dac_override,-dac_read_search"] if os.geteuid() == 0 else []

SHELL = r"""import QtQuick
import Quickshell
import Quickshell.Io
import "modules"

ShellRoot {
    id: root
    readonly property string mode: Quickshell.env("KEPT_MODE")
    property int step: 0
    property var states: []
    KeptCopy { id: copy; name: "preferences"; onStateChanged: root.states = root.states.concat([state]) }
    Process { id: outside; command: ["chmod", "700", Quickshell.env("KEPT_ROOT")] }
    function end(): void { console.log("KEPT " + JSON.stringify({ state: copy.state, states, doubt: copy.doubt, foreign: copy.foreign, entry: copy.entry, recalled: copy.recall() })); Qt.quit(); }
    readonly property bool still: copy.state !== "saving" && !copy.sending
    readonly property var steps: mode === "read" ? [() => { copy.recall(); return true; }]
        : mode === "burst" ? [
            // The answer to the first says nothing of the third.
            () => { copy.keep('{"a":1}'); copy.keep('{"a":2}'); copy.keep('{"a":3}'); return true; }, () => still && copy.entry?.data.a === 3 ]
        : mode === "aside" ? [
            () => { copy.keep('{"a":1}'); return true; }, () => still && copy.state === "pending",
            () => { copy.retry(); return true; }, () => still && copy.state === "pending",
            () => { outside.command = ["rm", "-r", copy.aside.path]; outside.running = true; return true; }, () => !outside.running,
            () => { copy.retry(); return true; }, () => still ]
        : mode === "stuck" ? [
            () => { copy.keep('{"a":1}'); return true; }, () => still && copy.state === "pending",
            () => { copy.keep('{"a":2}'); return true; }, () => still && copy.state === "pending",
            () => { outside.running = true; return true; }, () => !outside.running,
            () => { copy.retry(); return true; }, () => still ]
        : [() => { copy.keep('{"a":1}'); return true; }, () => still]
    Timer {
        interval: 20; repeat: true; running: true
        onTriggered: if (root.step === root.steps.length) root.end(); else if (root.steps[root.step]()) root.step++
    }
    Timer { interval: 8000; running: true; onTriggered: { console.log("KEPT_TIMEOUT", root.step, copy.state, JSON.stringify(root.states)); Qt.quit(); } }
}
"""


def run(temp, mode, copy=None, prepare=None, state_mode=None, home=None):
    """What KeptCopy says, and its folder."""
    case = Path(tempfile.mkdtemp(dir=temp))
    (case / "modules").mkdir()
    shutil.copy(ROOT / "modules/KeptCopy.qml", case / "modules/KeptCopy.qml")
    (case / "shell.qml").write_text(SHELL)
    (case / "BUILD.json").write_text('{"buildId":"b-1","repositoryRevision":"abc"}')
    state = case / "state"
    compat = state / "cortetsu/compat"
    (state / "cortetsu").mkdir(parents=True)
    if copy is not None:
        compat.mkdir(mode=0o755)
        (compat / "preferences.json").write_text(copy)
    if prepare:
        prepare(compat)
    if state_mode is not None:
        (state / "cortetsu").chmod(state_mode)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "QS_DISABLE_CRASH_HANDLER": "1", "HOME": home or "/nobody", "XDG_STATE_HOME": str(state),
           "XDG_CONFIG_HOME": "", "XDG_CACHE_HOME": str(case / "cache"), "XDG_RUNTIME_DIR": str(case), "KEPT_MODE": mode, "KEPT_ROOT": str(state / "cortetsu")}
    env.pop("WAYLAND_DISPLAY", None)
    try:
        result = subprocess.run([*AS_OWNER, "quickshell", "-p", str(case / "shell.qml"), "--no-color"], env=env, capture_output=True, text=True, timeout=20)
    finally:
        (state / "cortetsu").chmod(0o755)
    output = result.stdout + result.stderr
    lines = [line.split("KEPT ", 1)[1] for line in output.splitlines() if "KEPT {" in line]
    assert lines, f"{mode}: {output}"
    for marker in ("TypeError", "ReferenceError", "Binding loop"):
        assert marker not in output, output
    return json.loads(lines[0]), compat


def aside(text):
    return f"preferences.apartada-{hashlib.md5(text.encode()).hexdigest()[:8]}.json"


with tempfile.TemporaryDirectory(prefix="cortetsu-kept-") as temp:
    said, compat = run(temp, "keep")
    made = json.loads((compat / "preferences.json").read_text())
    assert (said["state"], made["data"], made["revision"], made["version"], made["generation"]) == ("kept", {"a": 1}, 1, "abc", "b-1"), (said, made)
    assert made["profile"] and "nobody" not in json.dumps(made), "it says whose it is and names nobody"
    assert compat.stat().st_mode & 0o777 == 0o700

    # What this one wrote, read by the same user and by another.
    text = (compat / "preferences.json").read_text()
    said, _ = run(temp, "read", text)
    assert (said["recalled"], said["doubt"]) == ({"a": 1}, ""), said
    said, other = run(temp, "keep", text, home="/somebody")
    assert (said["doubt"], said["foreign"], said["state"]) == ("profile", {"a": 1}, "kept"), said
    assert (other / aside(text)).read_text() == text, "set aside before its place is taken"
    assert json.loads((other / "preferences.json").read_text())["revision"] == 1

    # One of 7.1 names no owner: it is used, and nothing is made up about it.
    old = json.dumps({"schema": 1, "generation": "x", "revision": 7, "data": {"b": 1}})
    said, _ = run(temp, "read", old)
    assert (said["recalled"], said["doubt"], "profile" in said["entry"]) == ({"b": 1}, "", False), said
    said, compat = run(temp, "keep", old)
    assert json.loads((compat / "preferences.json").read_text())["revision"] == 8
    assert compat.stat().st_mode & 0o777 == 0o700 and (compat / "preferences.json").stat().st_mode & 0o077 == 0, "closed, though it was open"
    assert not list(compat.glob("*.apartada*"))

    for torn in ("{", "[]", "null", '{"schema":1,"data":[]}', '{"schema":9,"data":{}}', '{"schema":1,"data":null}'):
        said, compat = run(temp, "keep", torn)
        assert (said["doubt"], said["state"], said["recalled"]) == ("damaged", "kept", {"a": 1}), (torn, said)
        assert (compat / aside(torn)).read_text() == torn
    # What was set aside before stays; the same one again is not a second file.
    def earlier(folder):
        (folder / aside("[]")).write_text("[]")
        (folder / aside("{")).write_text("{")
    said, compat = run(temp, "keep", "{", prepare=earlier)
    assert said["state"] == "kept" and {path.name for path in compat.glob("*.apartada*")} == {aside("[]"), aside("{")}, said
    # It cannot be set aside, twice: its place is not taken, and it is still owed.
    said, compat = run(temp, "aside", "{", prepare=lambda folder: (folder / aside("{") / "x").mkdir(parents=True))
    assert said["states"] == ["saving", "pending", "saving", "pending", "saving", "kept"], said
    assert (compat / aside("{")).read_text() == "{" and json.loads((compat / "preferences.json").read_text())["data"] == {"a": 1}

    said, _ = run(temp, "burst")
    assert said["entry"]["data"] == {"a": 3} and said["state"] == "kept", said

    # No folder can be made: pending, and only the current text when it can.
    said, compat = run(temp, "stuck", state_mode=0o500)
    assert said["states"] == ["saving", "pending", "saving", "pending", "saving", "kept"], said
    assert json.loads((compat / "preferences.json").read_text())["data"] == {"a": 2}
    # A file where the folder goes.
    said, compat = run(temp, "keep", prepare=lambda folder: folder.write_text("x"))
    assert said["state"] == "pending" and compat.read_text() == "x", said

print("PASS: the copy for going back counts once it reads back, says when it is behind, and one that is damaged or of somebody else is set aside")
