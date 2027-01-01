#!/usr/bin/env python3
"""Nested Hyprland: a surface opened in the first seconds is whole, and stays so.

Closed surfaces are read by URL and compiled by WarmUp once the desktop is up.
Opening one meanwhile once left it broken («X is not a type») until the shell
was started again. Here the shell starts several times and each one opens the
dashboard, the calendar, the control center and Settings at another moment,
and then visits every page of Settings.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
from __future__ import annotations

import re
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

PAGES = re.findall(r'^\s+([a-z]+): Qt\.resolvedUrl', (H.REPO / "cortetsu/modules/settings/PageRegistry.qml").read_text(), re.M)
BROKEN = ("is not a type", "unavailable", "TypeError", "ReferenceError", "Binding loop", "Error loading", "File not found")


def main() -> int:
    assert len(PAGES) >= 28, PAGES
    with tempfile.TemporaryDirectory(prefix="cze", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        log = session.logs / "qs.log"

        def toggle(drawer: str) -> None:
            session.ipc("drawers", "toggle", drawer)

        def opened(drawer: str) -> bool:
            return session.ipc("drawers", "isOpen", drawer).stdout.strip() == "1"

        def healthy(when: str) -> None:
            bad = [line for line in log.read_text(errors="replace").splitlines() if any(word in line for word in BROKEN)]
            assert not bad, (when, bad[:6])

        try:
            session.start()
            for turn, wait in enumerate((0, 1.2, 1.8, 2.4, 3.0)):
                if turn:
                    session.restart_shell()
                time.sleep(wait)
                first = turn % 3
                for drawer in (["settings", "dashboard", "osd"][first:] + ["settings", "dashboard", "osd"][:first]):
                    toggle(drawer)
                    H.wait_for(lambda: opened(drawer), f"{drawer} a los {wait} s", 6)
                    time.sleep(0.15)
                    toggle(drawer)
                    H.wait_for(lambda: not opened(drawer), f"{drawer} se cierra", 6)
                session.ipc("calendar", "toggle")
                time.sleep(0.3)
                session.ipc("calendar", "toggle")
                healthy(f"arranque {turn}, a los {wait} s")
            print("ok  panel, calendario, centro de control y Ajustes abren enteros desde el primer segundo", flush=True)
            # The launcher and the session menu are built after the bar. Asked
            # for before that, they open at once and with the keyboard. The
            # wait is made longer than the test, so only being asked builds them.
            shell = session.shell_dir / "shell.qml"
            soon, late = "interval: 300; running: true; onTriggered: root.barUp", "interval: 600000; running: true; onTriggered: root.barUp"
            assert shell.read_text().count(soon) == 1
            shell.write_text(shell.read_text().replace(soon, late))
            for drawer in ("launcher", "session"):
                session.restart_shell()
                toggle(drawer)
                H.wait_for(lambda: opened(drawer), f"{drawer} recién arrancado", 6)
                H.wait_for(lambda: any(layer["namespace"] == f"cortetsu-{drawer}" for level in session.hjson("layers").values()
                                       for layers in level["levels"].values() for layer in layers), f"ventana de {drawer}", 6)
                time.sleep(0.6)
                session.tap(1)
                H.wait_for(lambda: not opened(drawer), f"Escape cierra {drawer}", 6)
                healthy(f"{drawer} recién arrancado")
            print("ok  el lanzador y la sesión pedidos antes de estar abren con el teclado puesto", flush=True)
            for page in PAGES:
                session.ipc("drawers", "settingsPage", page)
                time.sleep(0.25)
            assert opened("settings")
            healthy("páginas de Ajustes")
            print(f"ok  las {len(PAGES)} páginas de Ajustes se leen al visitarlas", flush=True)
        finally:
            session.stop()
    print("PASS: lo que se abre recién arrancado queda entero")
    return 0


if __name__ == "__main__":
    sys.exit(main())
