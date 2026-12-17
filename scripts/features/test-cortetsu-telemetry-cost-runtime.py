#!/usr/bin/env python3
"""Cpu and Storage launch few processes while a view holds them.

The production services run in a private offscreen Quickshell. `df` and the
hardware probe are shims that log each launch and then run the real program, so
the number of processes is counted, not read from the source. The intervals are
divided by TELEMETRY_SCALE (10) to keep the window short; the ratio between a
cadence and the window is what is asserted.

TELEMETRY_SERVICES_DIR points at another copy of the services (the "before"
measure is the same script over the previous revision).
"""
import json
import os
from pathlib import Path
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time

ROOT = Path(__file__).resolve().parents[2]
SCALE = 10
WINDOW = 4.0  # seconds, at scaled intervals

SHELL_QML = r'''
import QtQuick
import Quickshell
import Quickshell.Io
import "services"

ShellRoot {
    IpcHandler {
        target: "harness"
        function use(): void { Cpu.consumers = 1; Storage.consumers = 1; }
        function release(): void { Cpu.consumers = 0; Storage.consumers = 0; }
        function state(): string {
            return JSON.stringify({ cpu: Cpu.sampled, cpuTemp: Cpu.temperature, disks: Storage.disks.length });
        }
    }
}
'''

SHIM = '''#!/bin/sh
echo "$(basename "$0") $*" >> "$TELEMETRY_LOG"
exec "$TELEMETRY_REAL_{name}" "$@"
'''


def scaled(text: str) -> str:
    return re.sub(r"interval: (\d+)", lambda m: f"interval: {max(1, int(m.group(1)) // SCALE)}", text)


def stop(process):
    if process is None:
        return
    try:
        os.killpg(process.pid, signal.SIGTERM)
    except ProcessLookupError:
        pass
    try:
        process.wait(timeout=4)
    except subprocess.TimeoutExpired:
        os.killpg(process.pid, signal.SIGKILL)
        process.wait(timeout=4)


def launches(log: Path, line: str) -> int:
    return sum(1 for entry in log.read_text().splitlines() if entry == line) if log.exists() else 0


def main() -> int:
    quickshell = shutil.which("quickshell") or shutil.which("qs")
    real_df = shutil.which("df")
    if not quickshell or not real_df:
        raise RuntimeError("This runtime gate requires Quickshell and df")
    services = Path(os.environ.get("TELEMETRY_SERVICES_DIR", ROOT / "cortetsu/services"))
    probe = ROOT / "dist/native/cortetsu-hardware-probe"
    probe = probe if probe.is_file() else Path(shutil.which("cortetsu-hardware-probe") or Path.home() / ".local/bin/cortetsu-hardware-probe")
    if not probe.is_file():
        raise RuntimeError("Build the native hardware probe before running this gate")
    with tempfile.TemporaryDirectory(prefix="cztc", dir="/tmp") as temporary:
        base = Path(temporary)
        (base / "shell/services").mkdir(parents=True)
        (base / "shell/shell.qml").write_text(SHELL_QML)
        for name in ("Cpu", "Storage"):
            (base / f"shell/services/{name}.qml").write_text(scaled((services / f"{name}.qml").read_text()))
        shims = base / "bin"
        (base / ".local/bin").mkdir(parents=True)
        shims.mkdir()
        log = base / "launches.log"
        for directory, name, real in ((shims, "df", real_df), (base / ".local/bin", "cortetsu-hardware-probe", str(probe))):
            shim = directory / name
            shim.write_text(SHIM.replace("{name}", name.replace("-", "_").upper()))
            shim.chmod(0o700)
        env = {**os.environ, "HOME": str(base), "PATH": f"{shims}:{os.environ['PATH']}", "LANG": "C.UTF-8",
               "XDG_RUNTIME_DIR": str(base / "r"), "XDG_CONFIG_HOME": str(base / "cfg"),
               "XDG_STATE_HOME": str(base / "state"), "XDG_CACHE_HOME": str(base / "cache"),
               "QT_QPA_PLATFORM": "offscreen", "TELEMETRY_LOG": str(log),
               "TELEMETRY_REAL_DF": real_df, "TELEMETRY_REAL_CORTETSU_HARDWARE_PROBE": str(probe)}
        (base / "r").mkdir(mode=0o700)
        for variable in ("WAYLAND_DISPLAY", "DISPLAY"):
            env.pop(variable, None)
        proc = None
        with (base / "qs.log").open("w") as qs_log:
            try:
                proc = subprocess.Popen([quickshell, "-p", str(base / "shell/shell.qml"), "--no-color"], env=env,
                                        stdout=qs_log, stderr=subprocess.STDOUT, start_new_session=True)

                def ipc(method):
                    return subprocess.run([quickshell, "ipc", "--pid", str(proc.pid), "call", "harness", method],
                                          capture_output=True, text=True, timeout=4, env=env)

                deadline = time.monotonic() + 12
                while ipc("state").returncode != 0:
                    assert time.monotonic() < deadline and proc.poll() is None, "the fixture shell did not start"
                    time.sleep(0.1)
                assert not log.exists(), "nothing runs before a view holds the services"
                ipc("use")
                started = time.monotonic()
                while time.monotonic() - started < WINDOW:
                    time.sleep(0.05)
                elapsed = time.monotonic() - started
                state = json.loads(ipc("state").stdout)
                ipc("release")
                counts = {"df": launches(log, "df -kP -x tmpfs -x devtmpfs"), "probe": launches(log, "cortetsu-hardware-probe --cpu-temp")}
                time.sleep(1.0)
                after = {"df": launches(log, "df -kP -x tmpfs -x devtmpfs"), "probe": launches(log, "cortetsu-hardware-probe --cpu-temp")}
                assert after == counts, f"a released service kept launching processes: {counts} -> {after}"
            finally:
                stop(proc)
            print(f"launches in {elapsed:.1f} s at 1/{SCALE} of the real intervals: {counts}; state {state}")
            # Real intervals: Storage 15 s and Cpu temperature 10 s. The start
            # sample plus one per interval (and one of slack) is the most each
            # may launch; at the old 5 s and 2 s the same window gave 9 and 21.
            budget_df = 1 + int(elapsed / (15 / SCALE)) + 1
            budget_probe = 1 + int(elapsed / (10 / SCALE)) + 1
            assert state["disks"] > 0, "Storage still reads the disks"
            assert state["cpu"], "Cpu still reads the load"
            assert counts["df"] > 0, "df was never counted: did its arguments (-kP -x tmpfs -x devtmpfs) change in Storage.qml?"
            assert counts["probe"] > 0, "the probe was never counted: did its argument (--cpu-temp) or path change in Cpu.qml?"
            assert 1 <= counts["df"] <= budget_df, f"df launched {counts['df']} times, budget {budget_df}"
            assert 1 <= counts["probe"] <= budget_probe, f"the probe launched {counts['probe']} times, budget {budget_probe}"
    print("PASS: telemetry services launch no more processes than their cadence allows and stop on release")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (AssertionError, RuntimeError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        sys.exit(1)
