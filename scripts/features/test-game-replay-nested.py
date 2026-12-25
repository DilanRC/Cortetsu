#!/usr/bin/env python3
"""Nested Hyprland, two outputs: the last seconds are kept only with a game in sight.

The real GameReplay.qml follows a window with the class of a Steam game. The
recorder is a double that notes its arguments and the signals it gets: a nested
output has no encoder. What it asks of the real one is in tests/contracts.rs.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
from __future__ import annotations

import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

PROBE = '''
    IpcHandler {
        target: "replaytest"
        function on(value: bool): void { CortetsuConfig.gameReplay = value; }
        function told(): string { return CortetsuToaster.toasts.map(toast => `${toast.title}|${toast.message}`).join("\\n"); }
    }
'''
RECORDER = '''#!/bin/sh
[ "$1" = replay ] || exit 0
echo "start $2" >> "$HOME/replay.log"
echo $$ > "$HOME/pid"
[ -e "$HOME/broken" ] && exit 7
trap 'echo save >> "$HOME/replay.log"; echo /tmp/partida.mp4' USR1
trap 'echo stop >> "$HOME/replay.log"; exit 0' TERM INT
while :; do sleep 0.05; done
'''


def main() -> int:
    if not shutil.which("kitty"):
        print("BLOCKED: hace falta kitty", file=sys.stderr)
        return 2
    with tempfile.TemporaryDirectory(prefix="czr", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        main_file = session.shell_dir.resolve() / "shell.qml"
        text = main_file.read_text().replace("    ShellLifecycle {}\n", "    ShellLifecycle {}\n" + PROBE, 1)
        assert PROBE in text
        for line in ("import Quickshell.Io", 'import "modules"', 'import "services"'):
            if line not in text:
                text = line + "\n" + text
        main_file.write_text(text)
        recorder = session.base / "bin/cortetsu-record"
        recorder.unlink(missing_ok=True)
        recorder.write_text(RECORDER)
        recorder.chmod(0o755)
        log = session.home / "replay.log"
        log.touch()

        def calls() -> list[str]:
            return log.read_text().splitlines()

        def told() -> str:
            return session.ipc("replaytest", "told").stdout

        def window(name: str) -> dict | None:
            return next((c for c in session.hjson("clients") or [] if c["class"] == name), None)

        def launch(name: str) -> subprocess.Popen:
            process = subprocess.Popen(["kitty", "--config", "NONE", "--class", name, "sleep", "600"], env=session.env(),
                                       stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True)
            session.extra_clients.append(process)
            H.wait_for(lambda: window(name), name)
            return process

        def press() -> None:
            session.hyprctl("dispatch", 'hl.dsp.global("cortetsu:replaySave")')

        def fill(name: str) -> None:
            session.hyprctl("dispatch", f'hl.dsp.focus({{ window = "address:{window(name)["address"]}" }})')
            session.hyprctl("dispatch", 'hl.dsp.window.fullscreen({ mode = "fullscreen" })')

        def quiet(wanted: list[str], why: str) -> None:
            time.sleep(2.5)
            assert calls() == wanted, (why, calls())

        try:
            session.start(outputs=3)
            first, second = session.headless()[:2]
            session.focus_monitor(first)
            launch("steam_app_292030")
            fill("steam_app_292030")
            press()
            quiet([], "apagado no graba nada")
            assert not told().strip(), told()

            session.ipc("replaytest", "on", "true")
            H.wait_for(lambda: calls() == [f"start {first}"], "el juego ya abierto")
            press()
            H.wait_for(lambda: "Últimos 30 segundos guardados|/tmp/partida.mp4" in told(), "el aviso con el archivo")
            assert calls() == [f"start {first}", "save"], calls()
            print("con el juego a la vista guarda al pedirlo")

            base = next(m for m in session.monitors() if m["name"] == first)["activeWorkspace"]["id"]
            log.write_text("")
            session.hyprctl("dispatch", f'hl.dsp.focus({{ workspace = "{base + 6}" }})')
            H.wait_for(lambda: calls() == ["stop"], "otro escritorio delante")
            press()
            H.wait_for(lambda: "Nada que guardar|" in told(), "decir que no hay nada")
            session.hyprctl("dispatch", f'hl.dsp.focus({{ workspace = "{base}" }})')
            H.wait_for(lambda: calls() == ["stop", f"start {first}"], "de vuelta al juego")
            print("con otro escritorio delante se detiene, y vuelve con el juego")

            # The other output is somebody's chat: that does not stop it.
            session.focus_monitor(second)
            launch("editor")
            quiet(["stop", f"start {first}"], "la otra pantalla no cuenta")
            log.write_text("")
            fill("steam_app_292030")
            H.wait_for(lambda: calls() == ["stop"], "ya no llena la pantalla")
            quiet(["stop"], "en ventana no graba")
            fill("editor")
            quiet(["stop"], "otro programa a pantalla completa no es un juego")
            log.write_text("")
            fill("steam_app_292030")
            H.wait_for(lambda: calls() == [f"start {first}"], "a pantalla completa otra vez")
            session.ipc("replaytest", "on", "false")
            pid = (session.home / "pid").read_text().strip()
            H.wait_for(lambda: not Path(f"/proc/{pid}").exists(), "que el grabador se vaya al apagarlo")
            print("en ventana, con otro programa o apagado no graba")

            # A recorder that cannot start says so once.
            log.write_text("")
            (session.home / "broken").touch()
            session.ipc("replaytest", "on", "true")
            H.wait_for(lambda: "se cerró con el código 7" in told(), "decir que falló")
            quiet([f"start {first}"], "no lo intenta sin parar")
            wrong = [line for line in (session.logs / "qs.log").read_text(errors="replace").splitlines()
                     if any(word in line for word in ("TypeError", "ReferenceError", "GameReplay"))]
            assert not wrong, wrong[:5]
        finally:
            session.stop()
    print("PASS: los últimos segundos se guardan solo con un juego a la vista, y solo al pedirlo")
    return 0


if __name__ == "__main__":
    sys.exit(main())
