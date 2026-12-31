#!/usr/bin/env python3
"""A game that ends says how it went, also when it is killed; with the preference off MangoHud is left as it was.

The real GameLogs.qml, through the Loader of shell.qml, and the real helper in a
temporary home. The game is a process that writes a log as MangoHud does, a line
at a time, and dies by SIGKILL. `notify-send` is a double.
"""
import json
import os
import re
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
ROOT = REPO / "cortetsu"
NATIVE = next((path for path in (ROOT / "hardware-runtime-rs/target/release/cortetsu-hardware-runtime",
                                 REPO / "dist/native/cortetsu-hardware-runtime") if path.is_file()), None)
LOADER = re.search(r"    Loader \{\n        active: CortetsuConfig\.gameSummary\n.*?\n    \}\n", (ROOT / "shell.qml").read_text(), re.S).group()
SHELL = """import QtQuick
import Quickshell
import Quickshell.Io
import "modules"

ShellRoot {
    IpcHandler {
        target: "games"
        function on(value: bool): void { CortetsuConfig.gameSummary = value; }
    }
""" + LOADER + "}\n"
CONF = "fps\ngpu_temp\nposition=top-left"
HEAD = "os,cpu,gpu,ram,kernel,driver,cpuscheduler\nCachyOS,x,y,1,7.4,,powersave\nfps,frametime,cpu_load,gpu_temp,elapsed\n"


def log(path, frametimes, seconds):
    step = seconds * 1e9 / len(frametimes)
    path.write_text(HEAD + "".join(f"{1000 / ms:.3f},{ms},8.1,{70 + index % 9},{int(step * (index + 1))}\n" for index, ms in enumerate(frametimes)))


def main() -> int:
    if not NATIVE:
        print("BLOCKED: falta cortetsu-hardware-runtime compilado", file=sys.stderr)
        return 2
    with tempfile.TemporaryDirectory(prefix="cortetsu-games-") as temporary:
        base = Path(temporary)
        home, shell, binaries = base / "home", base / "shell", base / "bin"
        conf = home / ".config/MangoHud/MangoHud.conf"
        conf.parent.mkdir(parents=True)
        conf.write_text(CONF)
        (home / ".config/cortetsu").mkdir()
        (home / ".config/cortetsu/preferences.json").write_text('{"schema": 1}')
        (base / "run").mkdir(mode=0o700)
        binaries.mkdir()
        for name, body in (("cortetsu-hardware-probe", f'echo "$*" >> "{base}/calls"\nexec "{NATIVE}" cortetsu-hardware-probe "$@"'),
                           ("notify-send", f'for part; do printf "%s\\n" "$part"; done >> "{base}/notices"\necho == >> "{base}/notices"'),
                           ):
            (binaries / name).write_text(f"#!/bin/sh\n{body}\n")
            (binaries / name).chmod(0o755)
        for name in ("modules", "components", "services", "theme", "assets", "utils"):
            shutil.copytree(ROOT / name, shell / name)
        (shell / "shell.qml").write_text(SHELL)
        env = {"PATH": f"{binaries}:/usr/bin", "LANG": "C.UTF-8", "HOME": str(home), "XDG_RUNTIME_DIR": str(base / "run"),
               "QT_QPA_PLATFORM": "offscreen", "QS_DISABLE_CRASH_HANDLER": "1", "DBUS_SESSION_BUS_ADDRESS": f"unix:path={base}/none"}
        output = base / "qs.log"
        logs = home / ".local/state/cortetsu/games/logs"

        def read(name):
            path = base / name
            return path.read_text() if path.exists() else ""

        def wait(ready, what):
            end = time.monotonic() + 12
            while not ready():
                assert time.monotonic() < end, f"{what}\n{read('calls')}\n{read('qs.log')[-3000:]}"
                time.sleep(0.05)

        def turn(on):
            subprocess.run(["quickshell", "ipc", "-p", str(shell / "shell.qml"), "call", "games", "on", str(on).lower()],
                           env=env, check=True, capture_output=True, timeout=10)

        def collecting():
            return subprocess.run(["pgrep", "-f", f"^{NATIVE} cortetsu-hardware-probe --games collect"], text=True, capture_output=True).stdout.split()

        def notices():
            return [part.strip().splitlines()[-3:] for part in read("notices").split("==\n") if part.strip()]

        process = subprocess.Popen(["quickshell", "-p", str(shell / "shell.qml"), "--no-color"], env=env,
                                   stdout=output.open("w"), stderr=subprocess.STDOUT, start_new_session=True)
        game = None
        try:
            wait(lambda: "Configuration Loaded" in output.read_text(), "the shell")
            time.sleep(1)
            assert not read("calls") and conf.read_text() == CONF and not logs.exists(), "off, nothing"

            turn(True)
            wait(lambda: "collect" in read("calls"), "MangoHud ready")
            text = conf.read_text()
            assert text.startswith(CONF) and f"output_folder={logs}\nautostart_log=1\nlog_interval=100\n" in text, text

            # The first time: 100 FPS, and one frame in fifty of 40 ms.
            log(logs / "juego.exe_2026-12-24_20-00-00.csv", ([10.0] * 49 + [40.0]) * 20, 5400)
            wait(lambda: len(notices()) == 1, "the first notice")
            title, figures, compared = notices()[0]
            assert title == "Partida terminada: juego", title
            assert figures == "94 FPS de media · 1 % peor: 25 · GPU a 74 °C, máximo 78", figures
            assert compared == "1 h 30 min", compared

            # The second is running: nobody is told until it is killed.
            code = ("import sys,time\nf=open(sys.argv[1],'w'); f.write(sys.argv[2]); f.flush()\n"
                    "for i in range(1000):\n f.write(f'125,8.0,8.1,71,{(i+1)*100000000}\\n')\nf.flush(); time.sleep(600)")
            game = subprocess.Popen([sys.executable, "-c", code, str(logs / "juego.exe_2026-12-24_22-00-00.csv"), HEAD])
            time.sleep(1.5)
            waiting = collecting()
            assert len(waiting) == 1 and len(notices()) == 1, (waiting, notices())
            asleep = Path(f"/proc/{waiting[0]}/stat").read_text().rsplit(")", 1)[1].split()
            assert asleep[0] == "S" and int(asleep[11]) + int(asleep[12]) <= 3, asleep
            game.kill()
            game.wait()
            wait(lambda: len(notices()) == 2, "the notice of a game that was killed")
            assert notices()[1][1:] == ["125 FPS de media · 1 % peor: 125 · GPU a 71 °C, máximo 71", "2 min"], notices()[1]  # how it was played is unknown here: not compared

            # Too short to be a game, and one that is no log: kept out, once.
            log(logs / "menu_2026-12-24_22-10-00.csv", [10.0] * 50, 20)
            (logs / "roto_2026-12-24_22-11-00.csv").write_text("nada\n")
            store = home / ".local/state/cortetsu/games/history.json"
            wait(lambda: len(json.loads(store.read_text())) == 4, "every log read")
            assert len(notices()) == 2, notices()

            # Off in the middle of a game: nobody stays waiting for its end.
            game = subprocess.Popen([sys.executable, "-c", code, str(logs / "juego.exe_2026-12-24_22-30-00.csv"), HEAD])
            wait(lambda: collecting(), "the one that waits")
            turn(False)
            wait(lambda: conf.read_text() == CONF, "MangoHud as it was")
            wait(lambda: not collecting(), "that it leaves")
            game.kill()
            game.wait()
            time.sleep(0.5)
            assert len(notices()) == 2 and len(json.loads(store.read_text())) == 4, notices()
            calls = read("calls")
            log(logs / "juego.exe_2026-12-24_23-00-00.csv", [10.0] * 1000, 5400)
            time.sleep(1)
            assert read("calls") == calls and len(notices()) == 2, "off again, nothing"

            # A folder that was already chosen is the one that is watched, and it is not pruned.
            mine = home / "mis registros"
            mine.mkdir()
            conf.write_text(f"output_folder={mine}\n")
            turn(True)
            wait(lambda: read("calls").count("collect") > calls.count("collect"), "MangoHud ready again")
            log(mine / "otro.exe_2026-12-24_23-30-00.csv", [10.0] * 1000, 5400)
            wait(lambda: len(notices()) == 3 and notices()[2][0] == "Partida terminada: otro", "the notice from their folder")
            turn(False)
            wait(lambda: conf.read_text() == f"output_folder={mine}\n", "their file as it was")
            assert process.poll() is None
            for bad in ("TypeError", "ReferenceError", "is not a type"):
                assert bad not in output.read_text(), output.read_text()[-3000:]
        finally:
            if game:
                game.kill()
            process.send_signal(signal.SIGTERM)
            process.wait(timeout=10)
    print("PASS: a game says how it went when it ends or is killed, and off leaves MangoHud untouched")
    return 0


if __name__ == "__main__":
    sys.exit(main())
