#!/usr/bin/env python3
"""The Qt settings of shell.qml reach the running shell, not only its source.

Quickshell applies the `DefaultEnv` pragmas inside its own process, after it
starts, and takes them out again for the programs it launches. So neither
/proc/PID/environ (the block the kernel copied at exec) nor a child shows them.
This starts Quickshell with the pragmas of the real shell.qml and reads the
environment the process is using now, from its memory.

    test-shell-live-env-runtime.py          start one and check it
    test-shell-live-env-runtime.py PID      check a running shell (needs root)
"""
import os
import re
import struct
import subprocess
import sys
import tempfile
import time
from pathlib import Path

SHELL = Path(__file__).resolve().parents[2] / "cortetsu/shell.qml"


def live_environment(pid: int) -> dict[str, str]:
    """The strings `environ` of libc points to in process `pid` right now."""
    line = next(entry for entry in Path(f"/proc/{pid}/maps").read_text().splitlines()
                if re.search(r"/libc\.so\.6$", entry))
    base, library = int(line.split("-")[0], 16), line.split()[-1]
    symbols = subprocess.run(["nm", "-D", library], capture_output=True, text=True, check=True).stdout
    offset = int(re.search(r"^([0-9a-f]+) \w (?:__)?environ@", symbols, re.M)[1], 16)
    result = {}
    with open(f"/proc/{pid}/mem", "rb", 0) as memory:
        def read(address: int, size: int) -> bytes:
            memory.seek(address)
            return memory.read(size)
        table = struct.unpack("Q", read(base + offset, 8))[0]
        while address := struct.unpack("Q", read(table, 8))[0]:
            text = b""
            while b"\0" not in text:
                # Up to the end of the page: the next one may not be mapped.
                at = address + len(text)
                text += read(at, 4096 - at % 4096)
            name, _, value = text.split(b"\0", 1)[0].decode(errors="replace").partition("=")
            result[name] = value
            table += 8
    return result


def check(pid: int, wanted: dict[str, str]) -> None:
    live = live_environment(pid)
    wrong = {name: live.get(name) for name, value in wanted.items() if live.get(name) != value}
    assert not wrong, f"the running shell does not have {wrong}; expected {wanted}"


pragmas = re.findall(r"^//@ pragma .*$", SHELL.read_text(encoding="utf-8"), re.M)
defaults = dict(re.findall(r"^//@ pragma DefaultEnv (\w+)=(.*)$", "\n".join(pragmas), re.M))
assert defaults, "shell.qml has no DefaultEnv pragma"

if len(sys.argv) > 1:
    check(int(sys.argv[1]), defaults)
    print(f"PASS: shell {sys.argv[1]} runs with {defaults}")
    sys.exit()

with tempfile.TemporaryDirectory(prefix="cortetsu-live-env-") as temporary:
    folder = Path(temporary)
    config = folder / "shell.qml"
    config.write_text("\n".join(pragmas) + """
import QtQuick
import Quickshell
ShellRoot { Component.onCompleted: console.log("LIVE_ENV_READY") }
""")
    log = folder / "log"
    env = {name: value for name, value in os.environ.items() if name not in defaults and name != "WAYLAND_DISPLAY"}
    env |= {"QT_QPA_PLATFORM": "offscreen", "HOME": temporary, "XDG_RUNTIME_DIR": temporary,
            "XDG_CACHE_HOME": temporary, "QS_DISABLE_CRASH_HANDLER": "1"}
    with log.open("w") as output:
        shell = subprocess.Popen(["quickshell", "-p", str(config)], env=env, stdout=output, stderr=output)
    try:
        deadline = time.monotonic() + 30
        while "LIVE_ENV_READY" not in log.read_text() and shell.poll() is None and time.monotonic() < deadline:
            time.sleep(0.05)
        assert "LIVE_ENV_READY" in log.read_text(), log.read_text()
        check(shell.pid, defaults)
    finally:
        shell.kill()
        shell.wait()
print(f"PASS: {len(defaults)} DefaultEnv pragmas of shell.qml are live in the shell process")
