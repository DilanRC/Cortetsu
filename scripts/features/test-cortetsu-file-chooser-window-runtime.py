#!/usr/bin/env python3
"""The portal file chooser's real window, in a nested Hyprland.

The offscreen tests (test-cortetsu-file-chooser-runtime.py, -e2e.py) never map
FileChooserHost's layer window. On 2026-12-11 every «Guardar como» that carried
a filter (Brave: "*.[zZ][iI][pP]" and "Todos los archivos") froze the real shell
at 100 % CPU: the name field took half of its Flow's width, the Flow took its
width from its children until the layout set it, and with the filter beside the
name that polish loop never ended when the window was first shown.

Here the real shell runs in a nested Hyprland. A socket plays the
cortetsu-file-chooser helper: it hands the shell Brave's request line through
`qs ipc call filechooser request`. Checks, for a save with filters and for an
open with filters and a choice:

  - the shell says the dialog is on screen (`shown`);
  - the shell then sits idle (under 30 % of a core over 3 s) and still answers
    IPC within 5 s.

Run under scripts/verification/nested-regressions.py (a free eDP-1 workspace).
"""
from __future__ import annotations

import json
import os
from pathlib import Path
import socket
import subprocess
import sys
import tempfile
import threading
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

FILTERS = [
    {"name": "*.zip", "patterns": [{"kind": "glob", "value": "*.[zZ][iI][pP]"}]},
    {"name": "Todos los archivos", "patterns": [{"kind": "glob", "value": "*.*"}]},
]
BASE = {"appId": "", "acceptLabel": "", "modal": True, "multiple": False, "directory": False,
        "currentFile": "", "files": [], "currentFilter": -1, "currentFolder": ""}
REQUESTS = {
    # Brave's request of 2026-12-11, as the helper forwards it.
    "save": {**BASE, "method": "save", "title": "files.nexus-cdn.com desea guardar", "choices": [],
             "currentName": "Map Bench Warp 0.1.2 1450 0.1.2 2026-12-08T11-38Z nt4Sz8r45.zip", "filters": FILTERS},
    "open": {**BASE, "method": "open", "title": "Abrir", "currentName": "", "filters": FILTERS,
             "choices": [{"id": "enc", "label": "Codificación", "options": [{"id": "u", "label": "UTF-8"},
                                                                              {"id": "l", "label": "Latin-1"}],
                          "initial": "u"}]},
}


IDLE_MAX = 0.3     # of one core, over 3 s
IPC_TIMEOUT = 5    # seconds
SETTLE = 2.0       # seconds after `shown`


def ticks(pid: int) -> int:
    fields = Path(f"/proc/{pid}/stat").read_text().rsplit(")", 1)[1].split()
    return int(fields[11]) + int(fields[12])


def busy(pid: int, seconds: float = 3.0) -> float:
    start = ticks(pid)
    time.sleep(seconds)
    return (ticks(pid) - start) / os.sysconf("SC_CLK_TCK") / seconds


def show(session: H.Session, name: str, request: dict) -> list[str]:
    path = str(session.base / f"{name}.sock")
    server = socket.socket(socket.AF_UNIX)
    server.bind(path)
    server.listen(1)
    lines: list[str] = []

    def serve() -> None:
        client, _ = server.accept()
        client.sendall((json.dumps({**request, "token": name}) + "\n").encode())
        for line in client.makefile():
            lines.append(line.strip())

    threading.Thread(target=serve, daemon=True).start()
    assert session.ipc("filechooser", "request", path, name).returncode == 0, "filechooser request"
    H.wait_for(lambda: any('"shown"' in line for line in lines), f"{name}: the dialog is shown", timeout=20)
    return lines


def main() -> int:
    if not os.environ.get("WAYLAND_DISPLAY"):
        print("SKIP: requiere una sesión Wayland para anidar Hyprland")
        return 0
    missing = H.missing_tools()
    if missing:
        print(f"SKIP: faltan {', '.join(missing)}")
        return 0
    failures = []
    for name, request in REQUESTS.items():
        with tempfile.TemporaryDirectory(prefix="czf", dir="/tmp") as tmp:
            session = H.Session(Path(tmp))
            try:
                session.start()
                show(session, name, request)
                # `shown` leaves before the first polish ends; let the first frame,
                # the listing and the fonts settle before measuring.
                time.sleep(SETTLE)
                load = busy(session.shell.pid)
                if load > IDLE_MAX:
                    failures.append(f"{name}: the shell spins after showing the dialog ({load:.0%} of a core)")
                try:
                    answered = session.ipc("drawers", "list", timeout=IPC_TIMEOUT).returncode == 0
                except subprocess.TimeoutExpired:
                    answered = False
                if not answered:
                    failures.append(f"{name}: the shell stops answering IPC with the dialog open")
                print(f"{name}: shown, {load:.0%} of a core, IPC {'answers' if answered else 'silent'}")
            finally:
                session.stop()
    if failures:
        print("FAIL: " + "\n".join(failures))
        return 1
    print("PASS: the file chooser window opens for a save and an open with filters, and the shell stays idle and answers")
    return 0


if __name__ == "__main__":
    sys.exit(main())
