#!/usr/bin/env python3
"""Ajustes › Energía reads what the lid does from logind, and never invents it.

The real services/CortetsuSession.qml runs against fake `busctl` and
`dbus-monitor` programs first on PATH, so nothing touches the real logind.
Scenarios: suspend, ignore, a value this table does not know, a bus that fails,
garbled output and a bus that never answers. Every value that was not read must
stay null («Desconocido» in the page); the last good reading must not survive a
later failure. Red control (2026-12-19): a service that falls back to "suspend"
for an unread HandleLidSwitch fails the unanswered-logind scenarios.
"""
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"

FAKE_BUSCTL = """#!/bin/sh
# Fake busctl. $LID_SCENARIO names the answer; "flip" answers once, then fails.
method=""
for arg in "$@"; do case "$arg" in GetAll) method=GetAll ;; ListInhibitors) method=ListInhibitors ;; esac; done
[ -n "$method" ] || exit 0
count_file="$LID_STATE/count-$method"
count=$(cat "$count_file" 2>/dev/null || echo 0)
echo $((count + 1)) > "$count_file"
scenario="$LID_SCENARIO"
if [ "$scenario" = flip ]; then
  if [ "$count" -eq 0 ]; then scenario=suspend; else scenario=fail; fi
fi
case "$scenario:$method" in
  suspend:GetAll) cat "$LID_STATE/suspend.json" ;;
  suspend:ListInhibitors) cat "$LID_STATE/inhibitors.json" ;;
  ignore:GetAll) cat "$LID_STATE/ignore.json" ;;
  ignore:ListInhibitors) echo '{"type":"a(ssssuu)","data":[[]]}' ;;
  odd:GetAll) cat "$LID_STATE/odd.json" ;;
  odd:ListInhibitors) echo '{"type":"a(ssssuu)","data":[[]]}' ;;
  garbled:*) echo 'this is not json' ;;
  fail:*) echo 'Failed to call method' >&2; exit 1 ;;
  hang:*) sleep 30 ;;
esac
"""


def properties(handle, external, docked_policy, closed, docked):
    def s(value):
        return {"type": "s", "data": value}

    def b(value):
        return {"type": "b", "data": value}

    return {"type": "a{sv}", "data": [{
        "HandleLidSwitch": s(handle), "HandleLidSwitchExternalPower": s(external),
        "HandleLidSwitchDocked": s(docked_policy), "LidClosed": b(closed), "Docked": b(docked),
        "BlockInhibited": s("idle")}]}


SHELL = """import QtQuick
import Quickshell
import "services"

ShellRoot {
    id: root
    function snapshot() {
        return JSON.stringify({
            action: CortetsuSession.lidAction, external: CortetsuSession.lidActionExternalPower,
            docked: CortetsuSession.lidActionDocked, closed: CortetsuSession.lidClosed,
            dockedNow: CortetsuSession.docked, inhibitors: CortetsuSession.inhibitors,
            label: CortetsuSession.lidActionLabel(CortetsuSession.lidAction),
            externalLabel: CortetsuSession.lidActionLabel(CortetsuSession.lidActionExternalPower)
        });
    }
    Timer {
        interval: 50; running: true
        onTriggered: { CortetsuSession.lidReadTimeoutMs = 400; CortetsuSession.refreshLid(); first.start(); }
    }
    Timer { id: first; interval: 1500; onTriggered: { console.log("LID_STATE1", root.snapshot()); CortetsuSession.refreshLid(); second.start(); } }
    Timer { id: second; interval: 1500; onTriggered: { console.log("LID_STATE2", root.snapshot()); Qt.quit(); } }
}
"""


def run(scenario):
    with tempfile.TemporaryDirectory(prefix="cortetsu-lid-status-") as temporary:
        folder = Path(temporary)
        (folder / "services").mkdir()
        shutil.copy(ROOT / "services/CortetsuSession.qml", folder / "services/CortetsuSession.qml")
        (folder / "shell.qml").write_text(SHELL)
        state = folder / "state"
        fakes = folder / "fakes"
        state.mkdir()
        fakes.mkdir()
        (fakes / "busctl").write_text(FAKE_BUSCTL)
        (fakes / "dbus-monitor").write_text("#!/bin/sh\nexec sleep 8\n")
        for name in ("busctl", "dbus-monitor"):
            (fakes / name).chmod(0o755)
        (state / "suspend.json").write_text(json.dumps(properties("suspend", "", "ignore", False, True)))
        (state / "ignore.json").write_text(json.dumps(properties("ignore", "ignore", "ignore", True, False)))
        (state / "odd.json").write_text(json.dumps(properties("frobnicate", "suspend", "ignore", False, False)))
        (state / "inhibitors.json").write_text(json.dumps({"type": "a(ssssuu)", "data": [[
            ["sleep", "Cortetsu", "Lock before sleep", "delay", 1000, 1],
            ["handle-lid-switch", "Game", "Playing", "block", 1000, 2]]]}))
        result = subprocess.run(
            ["quickshell", "-p", str(folder / "shell.qml")],
            env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "PATH": f"{fakes}:{os.environ['PATH']}",
                 "LID_SCENARIO": scenario, "LID_STATE": str(state)},
            capture_output=True, text=True, timeout=30)
    output = result.stdout + result.stderr
    assert result.returncode == 0, output
    for marker in ("TypeError", "ReferenceError", " ERROR"):
        assert marker not in output, output
    states = {}
    for line in output.splitlines():
        for key in ("LID_STATE1", "LID_STATE2"):
            if key in line:
                states[key] = json.loads(line.split(key, 1)[1])
    assert set(states) == {"LID_STATE1", "LID_STATE2"}, output
    return states


UNKNOWN = {"action": None, "external": None, "docked": None, "closed": None, "dockedNow": None,
           "inhibitors": None, "label": "Desconocido", "externalLabel": "Desconocido"}

suspend = run("suspend")["LID_STATE1"]
assert suspend["action"] == "suspend" and suspend["label"] == "Suspende", suspend
# ExternalPower is empty on this machine: a read value, not an unknown one.
assert suspend["external"] == "" and suspend["docked"] == "ignore", suspend
assert suspend["closed"] is False and suspend["dockedNow"] is True, suspend
assert [(i["who"], i["mode"]) for i in suspend["inhibitors"]] == [("Cortetsu", "delay"), ("Game", "block")], suspend

ignore = run("ignore")["LID_STATE1"]
assert ignore["action"] == "ignore" and ignore["label"] == "No hace nada" and ignore["closed"] is True, ignore
assert ignore["inhibitors"] == [], "an empty list is read, and means none"

odd = run("odd")["LID_STATE1"]
assert odd["label"] == "frobnicate", "an action the table does not know is shown as logind spelled it"

for scenario in ("fail", "garbled", "hang"):
    got = run(scenario)["LID_STATE1"]
    assert got == UNKNOWN, (scenario, got)

# A good reading followed by a failing one must not stay on screen.
flip = run("flip")
assert flip["LID_STATE1"]["action"] == "suspend", flip
assert flip["LID_STATE2"] == UNKNOWN, flip["LID_STATE2"]

assert UNKNOWN["label"] != suspend["label"]
print("PASS: the lid page shows suspend, ignore, an unknown action and unanswered logind as read, never assumed")
