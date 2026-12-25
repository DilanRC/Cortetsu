#!/usr/bin/env python3
"""The user's scripts run when something changes, one that hangs is cut, and one others can write is refused.

The real `cortetsu-hook` in a temporary home, first alone and then called by the
real HookEvents.qml through the Loader of shell.qml. `notify-send` is a double.
It takes half a minute: that is what a script that hangs is given.
"""
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOT = REPO / "cortetsu"
NATIVE = next((path for path in (ROOT / "desktop-runtime-rs/target/release/cortetsu-desktop-runtime",
                                 REPO / "dist/native/cortetsu-desktop-runtime") if path.is_file()), None)
LOADER = re.search(r"    Loader \{\n        active: CortetsuConfig\.hooks\n.*?\n    \}\n", (ROOT / "shell.qml").read_text(), re.S).group()
SHELL = """import QtQuick
import Quickshell
import Quickshell.Io
import "modules"
import "services"

ShellRoot {
    IpcHandler {
        target: "test"
        function on(value: bool): void { CortetsuConfig.hooks = value; CortetsuConfig.save(); }
        function context(id: string): void { CortetsuContexts.record = Object.assign({}, CortetsuContexts.record, { active: id }); }
        function upgrade(state: string): void { SystemUpgrade.status = { state: state, updated: Date.now() }; }
    }
""" + LOADER + "}\n"


def main() -> int:
    if not NATIVE:
        print("BLOCKED: falta cortetsu-desktop-runtime compilado", file=sys.stderr)
        return 2
    with tempfile.TemporaryDirectory(prefix="cortetsu-hooks-") as temporary:
        base = Path(temporary)
        home, shell, binaries = base / "home", base / "shell", base / "bin"
        config, state = home / ".config/cortetsu", home / ".local/state/cortetsu"
        root, preferences = config / "hooks", config / "preferences.json"
        for folder in (config, state, binaries):
            folder.mkdir(parents=True)
        config.chmod(0o755)
        (base / "run").mkdir(mode=0o700)
        for name, body in (("cortetsu-hook", f'echo "$*" >> "{base}/calls"\nexec "{NATIVE}" cortetsu-hook "$@"'),
                           ("notify-send", f'for part; do printf "%s\\n" "$part"; done >> "{base}/notices"'),
                           ("cortetsu-launch-persistent", 'while [ "$1" != "--" ]; do shift; done; shift\nexec setsid "$@"')):
            (binaries / name).write_text(f"#!/bin/sh\n{body}\n")
            (binaries / name).chmod(0o755)
        env = {"PATH": f"{binaries}:/usr/bin", "LANG": "C.UTF-8", "HOME": str(home), "XDG_RUNTIME_DIR": str(base / "run"),
               "QT_QPA_PLATFORM": "offscreen", "QS_DISABLE_CRASH_HANDLER": "1", "DBUS_SESSION_BUS_ADDRESS": f"unix:path={base}/none"}

        def read(name):
            path = base / name
            return path.read_text() if path.exists() else ""

        def helper(*arguments):
            return subprocess.run([str(binaries / "cortetsu-hook"), *arguments], env=env, text=True, capture_output=True, timeout=60)

        def script(event, name, body, mode=0o700):
            path = root / f"{event}.d" / name
            path.write_text(f"#!/bin/sh\n{body}\n")
            path.chmod(mode)
            return path

        def rows():
            return {row["name"]: (row["state"], row["reason"]) for row in json.loads(helper("list").stdout)["hooks"]}

        # Off it does nothing, although there are scripts.
        assert helper("prepare").returncode == 0
        assert sorted(path.name for path in root.iterdir()) == ["context.d", "job.d", "monitors.d", "theme.d", "update.d"]
        assert root.stat().st_mode & 0o777 == 0o700
        write = f'echo "$0 $CORTETSU_EVENT $CORTETSU_CONTEXT" | sed "s|.*/||" >> "{base}/ran"'
        script("context", "20-b", write)
        script("context", "10-a", write)
        assert helper("run", "context", "context=gaming").returncode == 0 and not read("ran"), "off"
        preferences.write_text('{"schema": 1, "hooks": true}')
        script("context", "30-off", write, 0o600)
        script("context", "10-a~", write)
        script("context", ".swp", write)
        assert helper("run", "context", "context=mi modo; rm x").returncode == 0
        assert read("ran") == "10-a context mi modo; rm x\n20-b context mi modo; rm x\n", read("ran")
        assert not read("notices")
        for bad in (("run", "otro"), ("run", "context", "sin-igual"), ("run", "context", "event=x"), ("run", "../context"), ()):
            assert helper(*bad).returncode == 2, bad

        # Refused, and it says why: the file, its folder, or where a link leads.
        (base / "ran").unlink()
        script("context", "20-b", write, 0o722)
        elsewhere = base / "elsewhere"
        elsewhere.mkdir()
        elsewhere.chmod(0o777)
        (elsewhere / "real").write_text(f"#!/bin/sh\n{write}\n")
        (elsewhere / "real").chmod(0o755)
        (root / "context.d/40-link").symlink_to(elsewhere / "real")
        assert rows() == {"10-a": ("ready", ""), "20-b": ("refused", "otros usuarios pueden escribir en 20-b"), "30-off": ("off", ""),
                          "40-link": ("refused", "otros usuarios pueden escribir en elsewhere")}, rows()
        assert helper("run", "context", "context=x").returncode == 1
        assert read("ran") == "10-a context x\n", read("ran")
        assert "context.d/20-b: no se ejecuta: otros usuarios pueden escribir en 20-b" in read("notices"), read("notices")
        (root / "context.d").chmod(0o770)
        assert all(kind == "refused" for kind, _ in rows().values()), rows()
        (root / "context.d").chmod(0o700)
        for name in ("20-b", "40-link"):
            (root / "context.d" / name).unlink()

        # One that fails says it with its last words; the next one runs all the same.
        (base / "notices").unlink()
        script("job", "1-mal", "echo uno; echo 'falta la bombilla' >&2; exit 4")
        script("job", "2-bien", f'echo "$CORTETSU_NAME $CORTETSU_SECONDS" > "{base}/job"')
        assert helper("run", "job", "name=make", "seconds=90").returncode == 1
        assert read("job") == "make 90\n"
        assert "job.d/1-mal: código 4. falta la bombilla" in read("notices"), read("notices")
        assert "uno\nfalta la bombilla" in (state / "hooks/salida.log").read_text()

        # What may run is looked at when its turn comes, not when it was asked for.
        (base / "job").unlink()
        script("job", "1-mal", "sleep 1.5")
        second = script("job", "2-bien", f'echo "$CORTETSU_NAME" >> "{base}/job"')
        def queue(change):
            asked = []
            for name in ("uno", "dos"):
                asked.append(subprocess.Popen([str(binaries / "cortetsu-hook"), "run", "job", f"name={name}"], env=env))
                time.sleep(0.5)
            change()
            for one in asked:
                one.wait(20)
        queue(lambda: preferences.write_text('{"schema": 1, "hooks": false}'))
        assert read("job") == "uno\n", "turned off while the second waited: " + read("job")
        preferences.write_text('{"schema": 1, "hooks": true}')
        (base / "job").unlink()
        (root / "job.d/1-mal").write_text(f'#!/bin/sh\n[ "$CORTETSU_NAME" = uno ] || exit 0\nsleep 1.2; chmod 722 "{second}"\n')
        queue(lambda: None)
        assert read("job") == "uno\n", "it changed while the second waited: " + read("job")
        shutil.rmtree(root / "job.d")
        assert helper("run", "job").returncode == 0, "no folder"

        for name in ("modules", "components", "services", "theme", "assets", "utils"):
            shutil.copytree(ROOT / name, shell / name)
        (shell / "shell.qml").write_text(SHELL)
        output = base / "qs.log"
        preferences.write_text('{"schema": 1}')
        colours = {"name": "cortetsu", "mode": "dark", "colours": {"primary": "aabbcc"}}
        (state / "scheme.json").write_text(json.dumps(colours))
        for name in ("calls", "ran", "notices"):
            (base / name).unlink(missing_ok=True)

        def wait(ready, what, seconds=12):
            end = time.monotonic() + seconds
            while not ready():
                assert time.monotonic() < end, f"{what}\n{read('calls')}\n{read('qs.log')[-3000:]}"
                time.sleep(0.05)

        def ask(*arguments):
            start = time.monotonic()
            subprocess.run(["quickshell", "ipc", "-p", str(shell / "shell.qml"), "call", "test", *arguments],
                           env=env, check=True, capture_output=True, timeout=10)
            return time.monotonic() - start

        process = subprocess.Popen(["quickshell", "-p", str(shell / "shell.qml"), "--no-color"], env=env,
                                   stdout=output.open("w"), stderr=subprocess.STDOUT, start_new_session=True)
        try:
            wait(lambda: "Configuration Loaded" in output.read_text(), "the shell")
            time.sleep(1)
            ask("context", "gaming")
            time.sleep(2.5)
            assert not read("calls"), "off, nothing is called"

            ask("on", "true")
            wait(lambda: read("calls") == "prepare\n", "the folders")
            time.sleep(2.5)
            assert read("calls") == "prepare\n", "what there was is no change: " + read("calls")

            # A script that hangs, with a child that holds on: the shell answers, and it is cut.
            hung = script("context", "50-hung", f'trap "" TERM\nsleep 777 &\necho $! > "{base}/child"\nwait\nwait')
            ask("context", "battery")
            wait(lambda: read("child"), "the script")
            began = time.monotonic()
            assert "run context context=battery\n" in read("calls") and "10-a context battery" in read("ran"), read("calls")
            assert max(ask("context", "battery") for _ in range(5)) < 1, "the shell waits for it"
            hung.unlink()

            colours["mode"] = "light"
            (state / "scheme.json").write_text(json.dumps(colours))
            wait(lambda: "run theme theme=" in read("calls"), "the theme")
            assert "mode=light" in read("calls"), read("calls")
            # The next change of the same event waits its turn, and is not lost.
            ask("context", "normal")
            wait(lambda: "context=normal" in read("calls"), "the second change")
            assert "10-a context normal" not in read("ran")

            ask("upgrade", "running")
            ask("upgrade", "done")
            wait(lambda: "run update result=done\n" in read("calls"), "the upgrade")

            wait(lambda: "context.d/50-hung: se cortó a los 30 s" in read("notices"), "that it was cut", 40)
            assert 28 < time.monotonic() - began < 36, time.monotonic() - began
            # Dead is dead, although PID 1 (in a container) does not collect it.
            child = subprocess.run(["ps", "-o", "stat=", "-p", read("child").strip()], text=True, capture_output=True).stdout.strip()
            assert not child or child.startswith("Z"), f"its child is still there: {child}"
            wait(lambda: "10-a context normal" in read("ran"), "the turn of the second")

            ask("on", "false")
            before = read("calls")
            ask("context", "gaming")
            time.sleep(2.5)
            assert read("calls") == before, "off again, nothing"
            left = subprocess.run(["pgrep", "-f", f"^{NATIVE} cortetsu-hook"], text=True, capture_output=True).stdout
            assert not left, f"something stays resident: {left}"
            for bad in ("TypeError", "ReferenceError", "is not a type"):
                assert bad not in output.read_text(), output.read_text()[-3000:]
        finally:
            os.killpg(process.pid, signal.SIGTERM)
            process.wait(10)
    print("PASS: cada cambio ejecuta los scripts del usuario; el colgado se corta y el que otros pueden escribir se rechaza")
    return 0


if __name__ == "__main__":
    sys.exit(main())
