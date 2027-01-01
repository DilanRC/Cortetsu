#!/usr/bin/env python3
"""Cpu, Gpu and Storage keep one helper each while a view holds them.

The production services run in a private offscreen Quickshell. The hardware
probe is a shim that logs each launch and then becomes the real program, so the
number of processes is counted, not read from the source. The watch periods are
divided by TELEMETRY_SCALE (10): the window holds several samples of each, and
a service that launched a process per sample would show it.

Also covered: a killed helper comes back, and release leaves none running.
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
    QtObject {
        id: gpuSamples
        property int count: 0
        property Connections watch: Connections {
            target: Gpu
            function onDevicesChanged(): void { gpuSamples.count += 1; }
        }
    }
    IpcHandler {
        target: "harness"
        function use(views: int): void { Cpu.consumers = views; Gpu.consumers = views; Storage.consumers = views; }
        function release(): void { Cpu.consumers = 0; Gpu.consumers = 0; Storage.consumers = 0; }
        function state(): string {
            return JSON.stringify({ cpu: Cpu.sampled, cpuTemp: Cpu.temperature, disk: Storage.primaryDisk, gpuSamples: gpuSamples.count });
        }
    }
}
'''

SHIM = '''#!/bin/sh
echo "$$ $*" >> "$TELEMETRY_LOG"
exec "$TELEMETRY_REAL_PROBE" "$@"
'''


def scaled(text: str) -> str:
    text = re.sub(r"interval: (\d+)", lambda m: f"interval: {max(1, int(m.group(1)) // SCALE)}", text)
    return re.sub(r'"--watch", "(\d+)"', lambda m: f'"--watch", "{int(m.group(1)) / SCALE}"', text)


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


def launches(log: Path) -> dict[str, list[int]]:
    found = {"--cpu-temp": [], "--gpus": [], "--disk": []}
    for entry in log.read_text().splitlines() if log.exists() else ():
        pid, mode, *_ = entry.split()
        found[mode].append(int(pid))
    return found


def alive(pid: int) -> bool:
    try:
        return Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()[0] != "Z"
    except OSError:
        return False


def until(condition, message: str, seconds: float = 5.0) -> None:
    deadline = time.monotonic() + seconds
    while not condition():
        assert time.monotonic() < deadline, message
        time.sleep(0.05)


def main() -> int:
    quickshell = shutil.which("quickshell") or shutil.which("qs")
    if not quickshell:
        raise RuntimeError("This runtime gate requires Quickshell")
    services = ROOT / "cortetsu/services"
    probe = ROOT / "dist/native/cortetsu-hardware-probe"
    probe = probe if probe.is_file() else Path(shutil.which("cortetsu-hardware-probe") or Path.home() / ".local/bin/cortetsu-hardware-probe")
    if not probe.is_file():
        raise RuntimeError("Build the native hardware probe before running this gate")
    with tempfile.TemporaryDirectory(prefix="cztc", dir="/tmp") as temporary:
        base = Path(temporary)
        (base / "shell/services").mkdir(parents=True)
        (base / "shell/shell.qml").write_text(SHELL_QML)
        for name in ("Cpu", "Gpu", "Storage", "WatchProcess"):
            (base / f"shell/services/{name}.qml").write_text(scaled((services / f"{name}.qml").read_text()))
        (base / ".local/bin").mkdir(parents=True)
        log = base / "launches.log"
        shim = base / ".local/bin/cortetsu-hardware-probe"
        shim.write_text(SHIM)
        shim.chmod(0o700)
        env = {**os.environ, "HOME": str(base), "LANG": "C.UTF-8",
               "XDG_RUNTIME_DIR": str(base / "r"), "XDG_CONFIG_HOME": str(base / "cfg"),
               "XDG_STATE_HOME": str(base / "state"), "XDG_CACHE_HOME": str(base / "cache"),
               "QT_QPA_PLATFORM": "offscreen", "TELEMETRY_LOG": str(log),
               "TELEMETRY_REAL_PROBE": str(probe)}
        (base / "r").mkdir(mode=0o700)
        for variable in ("WAYLAND_DISPLAY", "DISPLAY"):
            env.pop(variable, None)
        proc = None
        with (base / "qs.log").open("w") as qs_log:
            try:
                proc = subprocess.Popen([quickshell, "-p", str(base / "shell/shell.qml"), "--no-color"], env=env,
                                        stdout=qs_log, stderr=subprocess.STDOUT, start_new_session=True)

                def ipc(method, *args):
                    return subprocess.run([quickshell, "ipc", "--pid", str(proc.pid), "call", "harness", method, *args],
                                          capture_output=True, text=True, timeout=4, env=env)

                deadline = time.monotonic() + 12
                while ipc("state").returncode != 0:
                    assert time.monotonic() < deadline and proc.poll() is None, "the fixture shell did not start"
                    time.sleep(0.1)
                assert not log.exists(), "nothing runs before a view holds the services"
                # Three views: one helper of each kind for all of them.
                ipc("use", "3")
                time.sleep(WINDOW)
                state = json.loads(ipc("state").stdout)
                counts = launches(log)
                print(f"launches in {WINDOW:.0f} s at 1/{SCALE} of the real periods: { {k: len(v) for k, v in counts.items()} }; state {state}")
                for mode, pids in counts.items():
                    assert len(pids) == 1, f"{mode} launched {len(pids)} processes for three views"
                    assert alive(pids[0]), f"{mode} died while a view held it"
                assert state["cpu"], "Cpu still reads the load"
                disk = state["disk"]
                assert disk["mount"] == "/" and 0 < disk["perc"] <= 1 and disk["free"] > 0, disk
                assert state["gpuSamples"] >= 5, f"the GPU stream stopped: {state['gpuSamples']} samples"

                os.kill(counts["--disk"][0], signal.SIGKILL)
                until(lambda: len(launches(log)["--disk"]) == 2, "a killed helper did not come back")

                # Two views leave, one of them with its output: the one that
                # stays keeps the same helpers, nothing is started again.
                held = launches(log)
                ipc("use", "1")
                time.sleep(1.0)
                assert launches(log) == held, "a view that left restarted a helper"
                assert all(alive(pids[-1]) for pids in held.values()), "the last view lost its helper"

                ipc("release")
                pids = [pid for group in launches(log).values() for pid in group]
                until(lambda: not any(map(alive, pids)), "a released service kept its helper running")
                time.sleep(1.0)
                assert sum(map(len, launches(log).values())) == len(pids), "a released service launched again"
            finally:
                stop(proc)
    print("PASS: telemetry services keep one helper per view, recover it and stop it on release")
    return 0


if __name__ == "__main__":
    try:
        sys.exit(main())
    except (AssertionError, RuntimeError) as error:
        print(f"FAIL: {error}", file=sys.stderr)
        sys.exit(1)
