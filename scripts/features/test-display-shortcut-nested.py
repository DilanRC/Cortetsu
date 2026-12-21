#!/usr/bin/env python3
"""Nested Hyprland: every request for the display manager opens Settings.

`displayManager` (SUPER+SHIFT+O, `qs ipc call display open`) is an alias: it
selects Sistema > Pantalla, opens Settings and lowers its own flag. Lowering it
inside its own change was a binding loop, and only one request in three worked.
Four rounds: request, Settings open and the flag down again, close.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
from __future__ import annotations

import sys
import tempfile
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

ROUNDS = 4


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="czd", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        try:
            session.start(outputs=2)
            # Settings is a window: on WAYLAND-1, without a frame clock, the shell blocks.
            session.focus_monitor(session.headless()[0])

            def is_open(surface: str) -> bool:
                return session.ipc("drawers", "isOpen", surface).stdout.strip() == "1"

            for number in range(1, ROUNDS + 1):
                session.ipc("display", "open")
                H.wait_for(lambda: is_open("settings"), f"petición {number}: Ajustes abierto", timeout=5)
                H.wait_for(lambda: not is_open("displayManager"), f"petición {number}: el alias se apaga", timeout=5)
                session.ipc("drawers", "toggle", "settings")
                H.wait_for(lambda: not is_open("settings"), f"petición {number}: Ajustes cerrado", timeout=5)
            log = (Path(tmp) / "logs/qs.log").read_text(errors="replace")
            loops = [line for line in log.splitlines() if "Binding loop" in line]
            assert not loops, f"bucles de enlaces: {loops[:3]}"
        finally:
            session.stop()
    print(f"PASS: {ROUNDS} peticiones seguidas del gestor de pantallas abren Ajustes, sin bucles de enlaces")
    return 0


if __name__ == "__main__":
    sys.exit(main())
