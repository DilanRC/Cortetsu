#!/usr/bin/env python3
"""Requests.cancel stops the curl process of a group and runs no callback.

The real services/Requests.qml runs in a private offscreen Quickshell with a
`curl` shim first on PATH: a URL containing "slow" records its pid and sleeps,
any other answers at once. The test starts two slow requests in one group, one
slow request in another group and one quick one; cancels the first group; and
checks which processes are alive, which callbacks ran and that `pending` empties.
"""
import json
import os
from pathlib import Path
import shutil
import signal
import subprocess
import tempfile
import time

ROOT = Path(__file__).resolve().parents[2]

SHELL = r'''
import QtQuick
import Quickshell
import Quickshell.Io
import "services"

ShellRoot {
    property var log: []
    function note(text) { log = log.concat([text]); }
    IpcHandler {
        target: "harness"
        function start(): void {
            Requests.get("http://a/slow1", () => note("a1 ok"), () => note("a1 error"), {}, "alpha");
            Requests.get("http://a/slow2", () => note("a2 ok"), () => note("a2 error"), {}, "alpha");
            Requests.get("http://b/slow", () => note("b ok"), () => note("b error"), {}, "beta");
            Requests.get("http://c/quick", text => note("c ok " + text.trim()), () => note("c error"));
        }
        // Twenty letters typed one after another, whose answers would come back
        // in the opposite order: each search cancels the one before.
        function type(): void {
            log = [];
            for (let i = 1; i <= 20; i++) {
                Requests.cancel("typing");
                Requests.get(`http://t/wait${(21 - i) * 20}`, () => note(`letter ${i}`), () => note(`error ${i}`), {}, "typing");
            }
        }
        function cancel(group: string): void { Requests.cancel(group); }
        function state(): string { return JSON.stringify({ log: log, pending: Requests.pending.length }); }
    }
}
'''

CURL = '''#!/bin/sh
case "$*" in
  *slow*) echo $$ >> "$REQUEST_PIDS"; exec sleep 30 ;;
  *wait*) sleep "$(printf '0.%03d' "${*##*wait}")"; echo late ;;
  *) echo quick ;;
esac
'''


def alive(pid: int) -> bool:
    try:
        os.kill(pid, 0)
    except ProcessLookupError:
        return False
    # A zombie still answers kill(0): read the state.
    try:
        return Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()[0] != "Z"
    except FileNotFoundError:
        return False


def wait_for(predicate, what, timeout=8.0):
    deadline = time.monotonic() + timeout
    while time.monotonic() < deadline:
        value = predicate()
        if value:
            return value
        time.sleep(0.05)
    raise AssertionError(f"timeout: {what}")


def main() -> None:
    quickshell = shutil.which("quickshell") or shutil.which("qs")
    assert quickshell, "Quickshell is required"
    with tempfile.TemporaryDirectory(prefix="czrc", dir="/tmp") as temporary:
        base = Path(temporary)
        (base / "shell/services").mkdir(parents=True)
        (base / "shell/shell.qml").write_text(SHELL)
        shutil.copyfile(ROOT / "cortetsu/services/Requests.qml", base / "shell/services/Requests.qml")
        bin_dir = base / "bin"
        bin_dir.mkdir()
        (bin_dir / "curl").write_text(CURL)
        (bin_dir / "curl").chmod(0o700)
        pids = base / "pids"
        (base / "r").mkdir(mode=0o700)
        env = {**os.environ, "HOME": str(base), "PATH": f"{bin_dir}:/usr/bin:/bin", "REQUEST_PIDS": str(pids),
               "XDG_RUNTIME_DIR": str(base / "r"), "QT_QPA_PLATFORM": "offscreen", "LANG": "C.UTF-8"}
        env.pop("WAYLAND_DISPLAY", None)
        with (base / "qs.log").open("w") as log:
            proc = subprocess.Popen([quickshell, "-p", str(base / "shell/shell.qml"), "--no-color"], env=env,
                                    stdout=log, stderr=subprocess.STDOUT, start_new_session=True)
            started = []
            try:
                def ipc(method, *args):
                    return subprocess.run([quickshell, "ipc", "--pid", str(proc.pid), "call", "harness", method, *args],
                                          capture_output=True, text=True, timeout=4, env=env)

                wait_for(lambda: ipc("state").returncode == 0, "the fixture shell starts")
                ipc("start")
                wait_for(lambda: pids.exists() and len(pids.read_text().split()) == 3, "three slow curls running")
                started = [int(pid) for pid in pids.read_text().split()]
                state = json.loads(wait_for(lambda: ipc("state").stdout or None, "state"))
                assert state["pending"] >= 3, state
                wait_for(lambda: any("c ok quick" in line for line in json.loads(ipc("state").stdout)["log"]), "the quick request answers")

                ipc("cancel", "")
                time.sleep(0.3)
                assert all(alive(pid) for pid in started), "an empty group cancels nothing"

                ipc("cancel", "alpha")
                # The two alpha processes die; beta's keeps running.
                wait_for(lambda: sum(alive(pid) for pid in started) == 1, "the alpha curls are stopped")
                state = json.loads(wait_for(lambda: ipc("state").stdout or None, "state"))
                assert not any(line.startswith("a") for line in state["log"]), f"a cancelled request ran a callback: {state['log']}"
                wait_for(lambda: json.loads(ipc("state").stdout)["pending"] == 1, "cancelled requests leave pending")

                ipc("cancel", "beta")
                wait_for(lambda: not any(alive(pid) for pid in started), "the beta curl is stopped")
                final = json.loads(wait_for(lambda: ipc("state").stdout or None, "state"))
                assert final["log"] == ["c ok quick"], final["log"]
                wait_for(lambda: json.loads(ipc("state").stdout)["pending"] == 0, "nothing is left pending")

                ipc("type")
                wait_for(lambda: json.loads(ipc("state").stdout)["pending"] == 0, "the typed searches end")
                time.sleep(0.6)
                typed = json.loads(ipc("state").stdout)["log"]
                assert typed == ["letter 20"], f"an older search answered: {typed}"
            finally:
                try:
                    os.killpg(proc.pid, signal.SIGTERM)
                except ProcessLookupError:
                    pass
                proc.wait(timeout=5)
                for pid in started:
                    if alive(pid):
                        os.kill(pid, signal.SIGKILL)
    print("PASS: Requests.cancel stops the curl of its group, runs no callback for it and leaves the rest running; of twenty searches only the last answers")


if __name__ == "__main__":
    main()
