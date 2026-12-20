#!/usr/bin/env python3
"""Runs fixture_AlarmService.qml under Quickshell in a private HOME.

The real cortetsu-alarm helper (linked into the private ~/.local/bin) runs as
the daemon the Alarm service owns, and as every command. Nothing reads or
writes the user's files, D-Bus (an unreachable address) or compositor
(offscreen platform). Also checks that the service starts exactly one daemon
and that it ends with the shell.
"""
from __future__ import annotations

import json
from pathlib import Path
import shutil
import subprocess
import tempfile
import time

REPO = Path(__file__).resolve().parents[2]
FIXTURE = REPO / "cortetsu/tests/qml/services/fixture_AlarmService.qml"
RUNTIME_FILES = (
    "modules/alarm/Alarm.qml",
    "modules/alarm/AlarmModel.js",
)


def daemons(home: Path) -> list[int]:
    found = []
    isolated_home = f"HOME={home}".encode()
    for proc in Path("/proc").iterdir():
        if not proc.name.isdigit():
            continue
        try:
            environment = (proc / "environ").read_bytes().split(b"\0")
            cmdline = (proc / "cmdline").read_bytes().split(b"\0")
        except OSError:
            continue
        # The helper wrapper execs the multicall binary; the isolated HOME in
        # its environment identifies the daemon this test owns.
        if isolated_home in environment and b"cortetsu-alarm" in cmdline and b"daemon" in cmdline:
            found.append(int(proc.name))
    return found


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="cal") as tmp:
        home = Path(tmp)
        bin_dir = home / ".local/bin"
        state = home / "state/cortetsu"
        for directory in (bin_dir, state, home / "cache", home / "config", home / "run"):
            directory.mkdir(parents=True)
        (home / "run").chmod(0o700)
        (bin_dir / "cortetsu-alarm").symlink_to(REPO / "cortetsu/bin/cortetsu-alarm")
        # An alarm left by a previous run, in the minimal shape of an older file.
        (state / "alarms.json").write_text(json.dumps({"alarms": [{"id": 1, "time": "07:00", "days": [1, 2, 3, 4, 5, 6, 7]}]}))
        env = {
            "PATH": "/usr/bin:/bin", "HOME": str(home), "XDG_STATE_HOME": str(home / "state"),
            "XDG_CACHE_HOME": str(home / "cache"), "XDG_CONFIG_HOME": str(home / "config"),
            "XDG_RUNTIME_DIR": str(home / "run"), "QT_QPA_PLATFORM": "offscreen",
            "DBUS_SESSION_BUS_ADDRESS": "unix:path=/nonexistent", "LANG": "C.UTF-8",
        }
        runtime = home / "runtime"
        for relative in RUNTIME_FILES:
            (runtime / relative).parent.mkdir(parents=True, exist_ok=True)
            shutil.copyfile(REPO / "cortetsu" / relative, runtime / relative)
        shutil.copyfile(FIXTURE, runtime / "shell.qml")
        shell = subprocess.Popen(["qs", "-p", str(runtime), "--no-color"], env=env, stdout=subprocess.PIPE,
                                 stderr=subprocess.STDOUT, text=True)
        seen: list[list[int]] = []
        deadline = time.monotonic() + 15
        while time.monotonic() < deadline and shell.poll() is None:
            seen.append(daemons(home))
            time.sleep(0.05)
        timed_out = False
        try:
            output, _ = shell.communicate(timeout=60)
        except subprocess.TimeoutExpired:
            timed_out = True
            shell.kill()
            output, _ = shell.communicate()
        print(output)
        assert not timed_out, "fixture did not exit within 60 seconds"
        assert "ALARM_PASS" in output, "fixture failed"
        max_daemons = max((len(pids) for pids in seen), default=0)
        assert max_daemons == 1, f"expected exactly one alarm daemon while the shell ran, saw {max_daemons}"
        end = time.monotonic() + 5
        while daemons(home) and time.monotonic() < end:
            time.sleep(0.05)
        assert not daemons(home), f"the daemon outlived the shell: {daemons(home)}"
        warnings = [line for line in output.splitlines() if " WARN" in line or "ERROR" in line]
        assert not warnings, warnings
    print("PASS: the Alarm service re-reads its file, sends every command through the helper and owns one daemon")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
