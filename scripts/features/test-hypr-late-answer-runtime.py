#!/usr/bin/env python3
"""An answer about the monitors that arrives late does not undo a newer event.

After each focus or workspace event the shell asks Hyprland for its monitors.
Another change may come before the answer is read, and the answer then says
what was true before it: Quickshell takes it, and the shell stayed on the
wrong monitor or workspace until the next change (the share picker opened on
the other screen, physical QA of 7.2).

The real CortetsuHypr runs against stand-in Hyprland sockets, so the order is
exact. Nothing touches a compositor.
"""
import json
import os
import re
import shutil
import socket
import subprocess
import sys
import tempfile
import threading
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
SHELL = """import QtQuick
import Quickshell
import "modules"

ShellRoot {
    readonly property string now: `${CortetsuHypr.focusedMonitor?.name ?? ""} ${CortetsuHypr.focusedWorkspace?.name ?? ""}`
    onNowChanged: console.log("NOW", now)
}
"""


class Hyprland:
    """Both sockets. `hold` keeps the next answer about the monitors, made when asked."""

    def __init__(self, folder: Path):
        folder.mkdir(parents=True)
        self.state = {"A": 1, "B": 11}
        self.focus = "A"
        self.hold = threading.Event()
        self.held = threading.Event()
        self.release = threading.Event()
        self.asked = 0
        self.client = None
        self.requests = self.listen(folder / ".socket.sock")
        self.events = self.listen(folder / ".socket2.sock")
        threading.Thread(target=self.serve, daemon=True).start()
        threading.Thread(target=self.accept, daemon=True).start()

    @staticmethod
    def listen(path: Path) -> socket.socket:
        server = socket.socket(socket.AF_UNIX)
        server.bind(str(path))
        server.listen(16)
        return server

    def accept(self) -> None:
        self.client, _ = self.events.accept()

    def serve(self) -> None:
        while True:
            try:
                connection, _ = self.requests.accept()
            except OSError:
                return
            threading.Thread(target=self.answer, args=(connection,), daemon=True).start()

    def workspace(self, number: int, monitor: str) -> dict:
        return {"id": number, "name": str(number), "monitor": monitor, "windows": 0, "hasfullscreen": False}

    def answer(self, connection: socket.socket) -> None:
        with connection:
            asked = connection.recv(4096).decode()
            if "monitors" in asked:
                self.asked += 1
                body = [{"id": i, "name": name, "description": name, "x": i * 1920, "y": 0, "width": 1920, "height": 1080, "scale": 1,
                         "focused": name == self.focus, "activeWorkspace": {"id": number, "name": str(number)}}
                        for i, (name, number) in enumerate(self.state.items())]
                if self.hold.is_set():
                    self.hold.clear()
                    self.held.set()
                    self.release.wait(5)
            elif "workspaces" in asked:
                body = [self.workspace(n, m) for n, m in ((1, "A"), (2, "A"), (3, "A"), (11, "B"))]
            elif "status" in asked:
                body = {"configProvider": "lua"}
            else:
                body = []
            connection.sendall(json.dumps(body).encode())

    def say(self, *lines: str) -> None:
        self.client.sendall("".join(f"{line}\n" for line in lines).encode())

    def go(self, monitor: str, workspace: int) -> None:
        moved, self.focus = monitor != self.focus, monitor
        self.state[monitor] = workspace
        if moved:
            self.say(f"focusedmon>>{monitor},{workspace}", f"focusedmonv2>>{monitor},{workspace}")
        else:
            self.say(f"workspace>>{workspace}", f"workspacev2>>{workspace},{workspace}")


def wait(condition, what: str, seconds: float = 8) -> None:
    end = time.monotonic() + seconds
    while time.monotonic() < end:
        if condition():
            return
        time.sleep(0.01)
    raise AssertionError(what)


with tempfile.TemporaryDirectory(prefix="czl", dir="/tmp") as temporary:
    folder = Path(temporary)
    tree = folder / "shell"
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, tree / name)
    (tree / "shell.qml").write_text(SHELL)
    (folder / "bin").mkdir()
    for name in ("hyprctl", "notify-send"):
        (folder / "bin" / name).write_text("#!/bin/sh\necho '[]'\n")
        (folder / "bin" / name).chmod(0o700)
    hyprland = Hyprland(folder / "run/hypr/late")
    os.chmod(folder / "run", 0o700)
    env = {k: v for k, v in os.environ.items() if k not in ("WAYLAND_DISPLAY", "DISPLAY", "DBUS_SESSION_BUS_ADDRESS")}
    env |= {"QT_QPA_PLATFORM": "offscreen", "XDG_RUNTIME_DIR": str(folder / "run"), "HYPRLAND_INSTANCE_SIGNATURE": "late", "HOME": str(folder / "home"),
            "XDG_CONFIG_HOME": str(folder / "home/.config"), "XDG_STATE_HOME": str(folder / "home/.local/state"), "XDG_CACHE_HOME": str(folder / "home/.cache"),
            "PATH": f"{folder / 'bin'}:{os.environ['PATH']}"}
    log = folder / "qs.log"
    with log.open("w") as output:
        shell = subprocess.Popen(["quickshell", "-p", str(tree / "shell.qml")], env=env, stdout=output, stderr=subprocess.STDOUT)

    def now() -> str:
        said = re.findall(r"NOW (.*)", re.sub(r"\x1b\[[0-9;]*m", "", log.read_text(errors="replace")))
        return said[-1].strip() if said else ""

    def race(first: tuple, second: tuple) -> None:
        """`second` happens after Hyprland wrote its answer about `first`."""
        hyprland.held.clear()
        hyprland.release.clear()
        hyprland.hold.set()
        hyprland.go(*first)
        wait(hyprland.held.is_set, "el shell pregunta por los monitores tras un cambio")
        hyprland.go(*second)
        wait(lambda: now() == f"{second[0]} {second[1]}", f"el evento más nuevo se aplica: {now()}")
        hyprland.release.set()
        time.sleep(0.5)
        if now() != f"{second[0]} {second[1]}":
            wrong.append(f"{first} → {second}: el shell se queda en «{now()}»")

    wrong: list[str] = []
    try:
        wait(lambda: hyprland.client is not None and now() == "A 1", "el shell lee el estado inicial")
        time.sleep(0.3)
        race(("B", 11), ("A", 1))
        hyprland.go("A", 1)
        wait(lambda: now() == "A 1", "de vuelta en A")
        race(("A", 2), ("A", 3))
        # One change alone costs one question, as before.
        time.sleep(0.2)
        before = hyprland.asked
        hyprland.go("B", 11)
        wait(lambda: now() == "B 11", "un cambio solo")
        time.sleep(0.3)
        assert hyprland.asked - before == 1, f"un cambio solo preguntó {hyprland.asked - before} veces"
        assert not wrong, "; ".join(wrong)
        for marker in ("TypeError", "ReferenceError", "Binding loop"):
            assert marker not in log.read_text(errors="replace"), marker
    except AssertionError:
        print(log.read_text(errors="replace")[-2500:], file=sys.stderr)
        raise
    finally:
        shell.terminate()
        shell.wait(10)

print("PASS: a late answer about the monitors does not undo a newer focus or workspace event, and one change asks once")
