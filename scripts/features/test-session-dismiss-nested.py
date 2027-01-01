#!/usr/bin/env python3
"""Nested Hyprland: the session menu closes with a click outside its panel.

A click on the panel, away from the buttons, keeps it open.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
from __future__ import annotations

import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="czd", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        try:
            session.start(outputs=2)
            session.focus_monitor(session.headless()[0])

            def is_open(surface: str) -> bool:
                return session.ipc("drawers", "isOpen", surface).stdout.strip() == "1"

            screen = session.area(next(m for m in session.monitors() if m["name"] == session.headless()[0]))
            centre_x = screen["x"] + screen["width"] // 2
            centre_y = screen["y"] + screen["height"] // 2
            session.ipc("drawers", "toggle", "session")
            H.wait_for(lambda: is_open("session"), "menú de sesión abierto", timeout=5)
            time.sleep(0.5)
            # The right margin of the 440 px panel: panel, no action.
            session.click(centre_x + 214, centre_y)
            time.sleep(0.5)
            assert is_open("session"), "un clic en el panel cerró el menú de sesión"
            session.click(screen["x"] + 20, centre_y)
            H.wait_for(lambda: not is_open("session"), "un clic fuera cierra el menú de sesión", timeout=5)
        finally:
            session.stop()
    print("PASS: el menú de sesión se cierra con un clic fuera y no con uno en el panel")
    return 0


if __name__ == "__main__":
    sys.exit(main())
