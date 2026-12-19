#!/usr/bin/env python3
"""Orbital's «Detener» (SUPER+W footer, Ctrl+D) and `qs ipc call orbital stop`
against the real services/Orbital.qml and the real SteamLibrary, in an
isolated offscreen Quickshell.

`cortetsu-orbital session` is a double that models the supervisor's contract
for stop: it keeps one renderer marker per animated monitor, removes it on
`{"op":"stop"}`, answers with a snapshot, or with an error event when told to
refuse. The real supervisor's stop (renderer surface gone, state `stopped`) is
covered by test-orbital-nested-playback.py.

Checks: the footer button is drawn only while the shown monitor has an
animated wallpaper, whatever is selected; clicking it, Ctrl+D and the IPC
function all end with state `stopped` and zero renderers for that monitor;
on a monitor that already shows the static wallpaper (or an unknown one) they
send nothing and the IPC returns false; a refused stop shows «No se pudo
detener · Reintentar» and the retry works.

Control rojo: the same run against an Orbital.qml whose stop() never sends
must fail, so a button that does nothing cannot pass.
"""
import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
QUICKSHELL = shutil.which("quickshell") or "quickshell"

FAKE = r"""#!/bin/sh
case "$1" in
  catalog) echo '{"entries":[],"assets":[],"errors":[]}'; exit 0 ;;
  session) ;;
  *) exit 0 ;;
esac
snap() {
  screen=$(cat "$STOP_FIXTURE/screen" 2>/dev/null)
  out=""
  for m in $screen HDMI-A-1; do
    if [ -e "$STOP_FIXTURE/renderers/$m" ]; then state=active; sel='{"location":"/w/x"}'; else state=stopped; sel=null; fi
    out="$out${out:+,}\"$m\":{\"state\":\"$state\",\"selection\":$sel}"
  done
  echo "{\"event\":\"snapshot\",\"outputs\":{$out},\"preferences\":{\"monitors\":{},\"previous\":{},\"favorites\":[],\"collections\":{},\"playlists\":{},\"profiles\":{},\"libraryRoots\":[],\"history\":[]},\"backends\":[]}"
}
snap
while read -r line; do
  echo "$line" >> "$STOP_FIXTURE/received.log"
  case "$line" in
    *'"op":"stop"'*)
      monitor=$(echo "$line" | sed 's/.*"monitor":"\([^"]*\)".*/\1/')
      if [ -e "$STOP_FIXTURE/refuse" ]; then
        echo '{"event":"error","code":"busy","message":"El renderer no respondió"}'
      else
        rm -f "$STOP_FIXTURE/renderers/$monitor"
      fi ;;
  esac
  snap
done
"""

SHELL = r"""import QtQuick
import QtTest
import Quickshell
import Quickshell.Io
import "modules/wallpaper"
import "services"

ShellRoot {
    id: shell
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (const child of item.children ?? []) { const f = find(child, name); if (f) return f; }
        return null;
    }
    TestEvent { id: events }
    FloatingWindow {
        implicitWidth: 1500; implicitHeight: 900; visible: true
        SteamLibrary { id: library; anchors.fill: parent; initialMonitor: "eDP-1"; focus: true }
    }
    IpcHandler {
        target: "harness"
        function state(): string {
            const button = shell.find(library, "weStop");
            return JSON.stringify({ screen: library.monitor, available: Orbital.available,
                phase: Orbital.output(library.monitor).state ?? "", stopVisible: button?.visible === true,
                label: button?.label ?? "", disabled: button?.disabled === true, name: button?.Accessible.name ?? "",
                stopPhase: library.stopPhase, error: Orbital.error });
        }
        function click(): bool { const b = shell.find(library, "weStop"); if (!b || !b.visible) return false; b.clicked(); return true; }
        function ctrlD(): bool { library.forceActiveFocus(); events.keyClick(Qt.Key_D, Qt.ControlModifier, -1); return true; }
        function poke(): bool { return Orbital.send({ op: "poke" }); }
    }
}
"""


def fail(message: str) -> None:
    raise AssertionError(message)


def run(label: str, mutate_stop: bool) -> None:
    with tempfile.TemporaryDirectory(prefix="czs", dir="/tmp") as temporary:
        base = Path(temporary)
        shell = base / "shell"
        for name in ("modules", "components", "services", "theme", "assets", "utils"):
            shutil.copytree(ROOT / name, shell / name)
        # The offscreen platform has one unnamed screen: the library shows the
        # monitor it is asked for, as it does on a real output.
        library = shell / "modules/wallpaper/SteamLibrary.qml"
        text = library.read_text()
        head = "    readonly property string monitor: Quickshell.screens.some(screen => screen.name === root.requestedMonitor)\n        ? root.requestedMonitor : Quickshell.screens[0]?.name || \"\"\n"
        assert head in text, "SteamLibrary.monitor changed: update the fixture"
        library.write_text(text.replace(head, "    readonly property string monitor: root.requestedMonitor\n"))
        if mutate_stop:
            orbital = shell / "services/Orbital.qml"
            text = orbital.read_text()
            marker = 'return send({ op: "stop", monitor });'
            assert marker in text, "Orbital.stop() changed: update the control"
            orbital.write_text(text.replace(marker, "return true;"))
        (shell / "shell.qml").write_text(SHELL)
        fixture = base / "fixture"
        (fixture / "renderers").mkdir(parents=True)
        (fixture / "received.log").write_text("")
        helper = base / "home/.local/bin/cortetsu-orbital"
        helper.parent.mkdir(parents=True)
        helper.write_text(FAKE)
        helper.chmod(0o755)
        runtime = base / "r"
        runtime.mkdir(mode=0o700)
        env = {"PATH": "/usr/bin:/bin", "HOME": str(base / "home"), "LANG": "C.UTF-8", "XDG_RUNTIME_DIR": str(runtime),
               "XDG_CONFIG_HOME": str(base / "home/.config"), "XDG_STATE_HOME": str(base / "state"),
               "XDG_CACHE_HOME": str(base / "cache"), "QT_QPA_PLATFORM": "offscreen", "STOP_FIXTURE": str(fixture),
               "QS_DISABLE_CRASH_HANDLER": "1"}
        (base / "home/.config/cortetsu").mkdir(parents=True)
        log = (base / "qs.log").open("w")
        proc = subprocess.Popen([QUICKSHELL, "-p", str(shell / "shell.qml"), "--no-color"], env=env,
                                stdout=log, stderr=subprocess.STDOUT, start_new_session=True)

        def call(function: str, *args: str) -> str | None:
            if proc.poll() is not None:
                fail(f"{label}: quickshell exited\n{(base / 'qs.log').read_text()[-3000:]}")
            result = subprocess.run([QUICKSHELL, "ipc", "--no-color", "--pid", str(proc.pid), "call", *function.split(), *args],
                                    capture_output=True, text=True, timeout=5, env=env)
            if result.returncode != 0 or "ERROR" in result.stdout:
                return None
            return result.stdout.strip()

        def state() -> dict | None:
            raw = call("harness state")
            return json.loads(raw) if raw else None

        def wait_for(predicate, what: str, timeout: float = 15.0):
            end = time.monotonic() + timeout
            last = None
            while time.monotonic() < end:
                last = state()
                if last and predicate(last):
                    return last
                time.sleep(0.15)
            fail(f"{label}: timeout waiting for {what}; last state {last}\n{(base / 'qs.log').read_text()[-2000:]}")

        def renderers(monitor: str) -> int:
            return int((fixture / "renderers" / monitor).exists())

        def stops(monitor: str) -> int:
            return sum(1 for line in (fixture / "received.log").read_text().splitlines()
                       if '"op":"stop"' in line and f'"monitor":"{monitor}"' in line)

        try:
            screen = wait_for(lambda s: s["screen"] != "" and s["available"], "the supervisor double")["screen"]
            (fixture / "screen").write_text(screen)

            # A static monitor: no button, Ctrl+D and the IPC do nothing.
            call("harness poke")
            wait_for(lambda s: s["phase"] == "stopped", "the shown monitor on its static wallpaper")
            state_now = state()
            if state_now["stopVisible"]:
                fail(f"{label}: Detener drawn on a static monitor")
            if call("orbital stop", screen) != "false" or call("orbital stop", "HDMI-A-1") != "false" or call("orbital stop", "DP-9") != "false":
                fail(f"{label}: ipc stop on a static or unknown monitor must return false")
            call("harness ctrlD")
            time.sleep(0.4)
            if stops(screen) or stops("HDMI-A-1") or stops("DP-9"):
                fail(f"{label}: a stop was sent for a monitor with nothing to stop")

            # The button.
            (fixture / "renderers" / screen).write_text("")
            call("harness poke")
            shown = wait_for(lambda s: s["stopVisible"], "Detener on an animated monitor")
            if shown["label"] != "Detener" or shown["name"] != "Detener" or shown["disabled"]:
                fail(f"{label}: Detener has the wrong label or accessible name: {shown}")
            if call("harness click") != "true":
                fail(f"{label}: the button could not be pressed")
            wait_for(lambda s: s["phase"] == "stopped" and not s["stopVisible"], "the button stopping the monitor")
            if renderers(screen) != 0 or stops(screen) != 1:
                fail(f"{label}: after the button: renderers={renderers(screen)} stops={stops(screen)}")

            # The IPC function.
            (fixture / "renderers" / screen).write_text("")
            call("harness poke")
            wait_for(lambda s: s["phase"] == "active", "an animated monitor again")
            if call("orbital stop", screen) != "true":
                fail(f"{label}: ipc stop must return true while it plays")
            wait_for(lambda s: s["phase"] == "stopped", "ipc stop reaching stopped")
            if renderers(screen) != 0 or stops(screen) != 2:
                fail(f"{label}: after ipc: renderers={renderers(screen)} stops={stops(screen)}")

            # The keyboard.
            (fixture / "renderers" / screen).write_text("")
            call("harness poke")
            wait_for(lambda s: s["phase"] == "active", "an animated monitor for Ctrl+D")
            call("harness ctrlD")
            wait_for(lambda s: s["phase"] == "stopped", "Ctrl+D reaching stopped")
            if renderers(screen) != 0 or stops(screen) != 3:
                fail(f"{label}: after Ctrl+D: renderers={renderers(screen)} stops={stops(screen)}")

            # A refused stop shows the error and the retry works.
            (fixture / "renderers" / screen).write_text("")
            (fixture / "refuse").write_text("")
            call("harness poke")
            wait_for(lambda s: s["stopVisible"], "Detener before the refusal")
            call("harness click")
            failed = wait_for(lambda s: s["stopPhase"] == "failed", "the refusal reported")
            if "Reintentar" not in failed["label"] or not failed["stopVisible"] or renderers(screen) != 1:
                fail(f"{label}: a refused stop must keep the monitor playing and offer Reintentar: {failed}")
            (fixture / "refuse").unlink()
            call("harness click")
            wait_for(lambda s: s["phase"] == "stopped" and s["stopPhase"] == "", "the retry stopping the monitor")
            if renderers(screen) != 0:
                fail(f"{label}: the retry left a renderer")
        finally:
            proc.terminate()
            try:
                proc.wait(5)
            except subprocess.TimeoutExpired:
                proc.kill()
            log.close()
        output = (base / "qs.log").read_text()
        for marker in ("TypeError", "ReferenceError", "is not a type", "Binding loop", "is not a function"):
            if marker in output:
                fail(f"{label}: {marker} in the log\n{output[-3000:]}")


run("real", mutate_stop=False)

# Control rojo: a stop() that never reaches the supervisor must be caught.
try:
    run("control", mutate_stop=True)
except AssertionError as caught:
    print("control rojo failed as expected:", str(caught).splitlines()[0][:200])
else:
    sys.exit("FAIL: the control (stop() that sends nothing) passed; the test cannot see a dead button")

print("PASS: Detener (button, Ctrl+D and `qs ipc call orbital stop`) leaves the monitor stopped with no renderer, does nothing on a static one, reports a refusal and retries; a stop that sends nothing fails the test")
