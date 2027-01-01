#!/usr/bin/env python3
"""One recording, two screens at 1.25, and everything that can end it (7.2 F10).

The recorder is a double: it writes a whole file and, like the real one, says
nothing when what it records is taken away. What is simulated is that loss with
the process alive, before and after stopping from the Hub, and the process dying
at the very moment the Hub stops it. Each recording ends once, with one notice
and its file, and nothing is copied or read.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
import json
import os
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/integration"))
import launcher_harness as H  # noqa: E402

# Where its button is on each screen; StatusPill is made once for each.
WHERE = '''
    IpcHandler {
        target: "pill-" + (root.QsWindow.window?.screen?.name ?? "")
        function where(): string {
            if (!recordingItem.visible) return "";
            const at = recordingItem.mapToItem(null, recordingItem.width / 2, recordingItem.height / 2);
            return JSON.stringify([at.x, at.y]);
        }
    }
'''
RECORDER = '''#!/bin/sh
if [ "$1" = --list-monitors ]; then for m in %(monitors)s; do echo "$m|1920x1080"; done; exit 0; fi
echo "$*" >> "%(base)s/runs"
while [ $# -gt 0 ]; do [ "$1" = -o ] && out=$2; shift; done
printf '\\000\\000\\000\\010ftyp\\000\\000\\000\\010mdat\\000\\000\\000\\010moov' > "$out"
trap 'exit 0' INT TERM
trap : USR2
while :; do [ -e "%(base)s/withdrawn" ] || echo . >> "%(base)s/frames"; sleep 0.05; done
'''


def main() -> int:
    native = ROOT / "dist/native/cortetsu-desktop-runtime"
    if not native.is_file():
        print("BLOCKED: falta dist/native (scripts/build-native.sh)", file=sys.stderr)
        return 2
    os.environ["CORTETSU_TEST_SCALES"] = "1.25,1.25"
    with tempfile.TemporaryDirectory(prefix="czr", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        base = session.base
        pill = session.shell_dir.resolve() / "modules/StatusPill.qml"
        text = pill.read_text()
        item = "            StatusPillItem {\n                visible: root.recordingActive\n"
        assert text.count(item) == 1
        text = text.replace(item, item.replace("{\n", "{\n                id: recordingItem\n", 1)).rstrip()
        pill.write_text(text[:-1].replace("import QtQuick\n", "import QtQuick\nimport Quickshell\nimport Quickshell.Io\n", 1) + WHERE + "}\n")

        def program(name: str, body: str) -> None:
            (base / "bin" / name).write_text(body)
            (base / "bin" / name).chmod(0o755)
        program("cortetsu-record", f'#!/bin/sh\n[ "$1" = stop ] && echo "$*" >> "{base}/stops"\nexec "{native}" cortetsu-record "$@"\n')
        program("notify-send", f'#!/bin/sh\nprintf "%s\\n" "$*" | tr "\\n" " " >> "{base}/notices"; echo >> "{base}/notices"; echo 7\n')
        # Copying and reading: nobody asks for either.
        program("cortetsu-area-capture", f'#!/bin/sh\necho "$*" >> "{base}/uninvited"\n')
        program("wl-copy", f'#!/bin/sh\necho "$*" >> "{base}/uninvited"\n')
        saved = base / "saved"
        preferences = session.home / ".config/cortetsu/preferences.json"
        preferences.parent.mkdir(parents=True, exist_ok=True)
        preferences.write_text(json.dumps({"schema": 1, "screenRecordSavePath": str(saved)}))
        pids: set[int] = set()
        try:
            session.start(outputs=3)
            screens = list(session.scaled)[:2]
            program("gpu-screen-recorder", RECORDER % {"monitors": " ".join(screens), "base": base})
            areas = {m["name"]: session.area(m) for m in session.monitors()}
            state_file = Path(session.env().get("XDG_STATE_HOME", session.home / ".local/state")) / "cortetsu/record/state.json"

            def state() -> dict:
                try:
                    return json.loads(state_file.read_text())
                except (OSError, ValueError):
                    return {}

            def shown() -> dict:
                return {name: at for name in screens if (at := session.ipc(f"pill-{name}", "where").stdout.strip())}

            def lines(name: str) -> list[str]:
                return (base / name).read_text().splitlines() if (base / name).exists() else []

            def said() -> list[str]:
                return [line for line in lines("notices") if line.startswith("-a cortetsu ")]

            def running(what: str) -> int:
                H.wait_for(lambda: len(shown()) == 2, f"{what}: se ve en las dos pantallas")
                H.settled(shown, f"{what}: el Hub quieto")
                pids.add(state()["pid"])
                return state()["pid"]

            def press(name: str) -> None:
                at = json.loads(shown()[name])
                layer = next(layer for level in session.hjson("layers")[name]["levels"].values() for layer in level
                             if layer["namespace"] == "cortetsu-bottom-hub")
                session.click(round(layer["x"] + at[0]), round(layer["y"] + at[1]))
                session.move(areas[name]["x"] + 40, areas[name]["y"] + 40)

            def ended(what: str, count: int, title: str = "") -> None:
                H.wait_for(lambda: not shown() and not state(), f"{what}: termina en las dos pantallas")
                time.sleep(1.2)  # the shell asks every second: nothing is left to end twice
                ends = [line for line in said() if "Grabando" not in line]
                files = sorted(saved.glob("*"))
                assert len(ends) == count and len(files) == count, (what, lines("notices"), files)
                assert title in ends[-1], (what, ends[-1])
                assert not shown() and not state(), what
                print(f"ok  {what}: {files[-1].suffix}, un aviso", flush=True)

            def shortcut(*args: str) -> subprocess.Popen:
                return subprocess.Popen([base / "bin/cortetsu-record", *args], env=session.env(),
                                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)

            shortcut("toggle").wait(10)
            running("desde el atajo")
            # The Hub first: once the recording is over its button is gone, and
            # the same place belongs to the control beside it.
            press(screens[0])
            shortcut("stop").wait(10)
            ended("Hub y atajo a la vez", 1)
            assert len(lines("stops")) == 2, lines("stops")

            # A region of the second screen, by pointer.
            area = areas[screens[1]]
            session.focus_monitor(screens[1])
            session.ipc("picker", "record")
            time.sleep(0.8)
            x, y = area["x"] + 200, area["y"] + 160
            session.move(x, y)
            time.sleep(0.1)
            session.send(f"button {H.BTN_LEFT} 1")
            for step in (20, 120, 240):
                time.sleep(0.1)
                session.move(x + step, y + step // 2)
            time.sleep(0.1)
            session.send(f"button {H.BTN_LEFT} 0")
            running("la región")
            assert f"240x120+{x}+{y}" in lines("runs")[-1], lines("runs")[-1]
            # What it records goes, and it lives on: nothing says so, and the
            # shell does not make a cause up; it goes on until it is stopped.
            (base / "withdrawn").touch()
            time.sleep(1.5)
            count = len(lines("frames"))
            time.sleep(1.2)
            assert len(lines("frames")) == count and len(shown()) == 2 and len(said()) == 2 + 1, said()
            press(screens[1])
            ended("retirada con el grabador vivo, y después el Hub", 2)
            (base / "withdrawn").unlink()

            shortcut("start").wait(10)
            pid = running("una tercera")
            press(screens[0])
            (base / "withdrawn").touch()
            ended("el Hub, y retirada mientras cierra", 3)
            (base / "withdrawn").unlink()

            shortcut("start").wait(10)
            pid = running("una cuarta")
            os.kill(pid, signal.SIGKILL)
            press(screens[1])
            ended("el proceso muere al detenerla", 4)

            # An order that was meant for one that is over.
            old = f"--session={pid}-1"
            shortcut("start").wait(10)
            running("una quinta")
            shortcut("stop", old).wait(10)
            time.sleep(1.2)
            assert len(shown()) == 2 and state(), "una orden antigua cerró otra grabación"
            press(screens[0])
            ended("la orden antigua no la toca", 5)

            assert len(lines("runs")) == 5 and not lines("uninvited"), (lines("runs"), lines("uninvited"))
            log = (session.logs / "qs.log").read_text(errors="replace")
            bad = [line for line in log.splitlines() if any(w in line for w in ("TypeError", "ReferenceError", "Binding loop", "is not a type"))]
            assert not bad, bad[:8]
        finally:
            for pid in pids:
                try:
                    if "gpu-screen-recorder" in Path(f"/proc/{pid}/cmdline").read_text():
                        os.kill(pid, signal.SIGKILL)
                except OSError:
                    pass
            session.stop()
    print("PASS: una grabación, un final y un aviso, se pare desde donde se pare")
    return 0


if __name__ == "__main__":
    sys.exit(main())
