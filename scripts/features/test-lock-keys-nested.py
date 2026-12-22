#!/usr/bin/env python3
"""Nested Hyprland: a lock key makes the shell read its state, without polling.

Caps Lock and Num Lock have no compositor event, so keybinds.lua binds them to
a global shortcut. The key must still reach the focused window, the shell must
see both the lock and the unlock and announce them, the other shortcuts must
work with both locks on, and nothing may ask while nobody types.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
from __future__ import annotations

import json
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

KEY_A, KEY_CAPSLOCK, KEY_NUMLOCK, KEY_LEFTSHIFT, KEY_LEFTMETA, KEY_I = 30, 58, 69, 42, 125, 23


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="czk", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        answers = session.base / "answers"
        answers.mkdir()
        wrapper = session.base / "bin/hyprctl"
        wrapper.write_text(
            "#!/bin/sh\n"
            f'case "$*" in *devices*) /usr/bin/hyprctl "$@" | tee "{answers}/$(date +%s%N)" ;;\n'
            '*) exec /usr/bin/hyprctl "$@" ;; esac\n')
        wrapper.chmod(0o755)

        def seen() -> list[tuple[bool, bool]]:
            """What the shell was told each time it asked: (caps, num)."""
            states = []
            for path in sorted(answers.iterdir()):
                try:
                    keyboards = json.loads(path.read_text())["keyboards"]
                except (ValueError, KeyError):
                    continue
                main_one = next((k for k in keyboards if k["main"]), keyboards[0])
                states.append((main_one["capsLock"], main_one["numLock"]))
            return states

        def announced(title: str, on: bool) -> bool:
            """The newest toast says so."""
            newest = session.ipc("toaster", "list").stdout.split("\n")[0].split("\t")
            return newest == [title, "Activado" if on else "Desactivado"]

        try:
            session.start()
            sink = session.start_client()
            time.sleep(1)
            asked = len(seen())
            time.sleep(4)
            assert len(seen()) == asked, "el shell pregunta por el teclado sin que nadie escriba"

            caps, num = seen()[-1]
            session.tap(KEY_CAPSLOCK)
            H.wait_for(lambda: seen()[-1] == (not caps, num), "Bloq Mayús llega al shell", timeout=3)
            H.wait_for(lambda: announced("Caps Lock", not caps), "el aviso de Bloq Mayús", timeout=3)
            session.tap(KEY_A)
            H.wait_for(lambda: sink.read_text()[-1:] == ("a" if caps else "A"), "Bloq Mayús llega a la ventana", timeout=3)
            session.tap(KEY_CAPSLOCK)
            H.wait_for(lambda: seen()[-1] == (caps, num), "el desbloqueo llega al shell", timeout=3)
            H.wait_for(lambda: announced("Caps Lock", caps), "el aviso del desbloqueo", timeout=3)
            session.chord(KEY_LEFTSHIFT, KEY_CAPSLOCK)
            H.wait_for(lambda: seen()[-1] == (not caps, num), "Bloq Mayús con Mayús pulsada llega al shell", timeout=3)
            session.tap(KEY_NUMLOCK)
            H.wait_for(lambda: seen()[-1] == (not caps, not num), "Bloq Num llega al shell", timeout=3)
            H.wait_for(lambda: announced("Num Lock", not num), "el aviso de Bloq Num", timeout=3)

            # The locks are modifiers for the compositor: no other bind may mind.
            for opened in ("1", "0"):
                session.chord(KEY_LEFTMETA, KEY_I)
                H.wait_for(lambda: session.ipc("drawers", "isOpen", "settings").stdout.strip() == opened,
                           f"SUPER+I con los dos bloqueos puestos (abierto={opened})", timeout=5)

            session.restart_shell()
            H.wait_for(lambda: seen()[-1] == (not caps, not num), "el estado se lee al arrancar", timeout=10)
        finally:
            session.stop()
    print("PASS: las teclas de bloqueo llegan al shell como evento, sin sondeo, con su aviso, y también a la ventana; "
          "SUPER+I funciona con las dos puestas")
    return 0


if __name__ == "__main__":
    sys.exit(main())
