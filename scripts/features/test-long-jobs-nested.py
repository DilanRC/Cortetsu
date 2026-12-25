#!/usr/bin/env python3
"""Nested Hyprland, two outputs: the notice of a long command brings back its tab.

Real kitty, fish and shell. A command that ends in front of whoever ran it says
nothing; one in a tab that is behind, with the focus on the other output, gives
one notice, and its button returns to that output, that window and that tab.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
from __future__ import annotations

import json
import os
import shutil
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

PRESS = '''
    IpcHandler {
        target: "longjobs"
        // The harness has no helpers: other notices are theirs.
        function own(): var { return Notifs.list.filter(item => item.appName === "kitty"); }
        function told(): string { return JSON.stringify(own().map(item => item.summary)); }
        function press(text: string): void { own()[0].actions.find(action => action.text === text).invoke(); }
    }
'''


class Terminal:
    def __init__(self, session, name, output):
        self.session, self.name = session, name
        self.socket = f"unix:{session.base}/{name}.sock"
        session.focus_monitor(output)
        env = {**session.env(), "SHELL": "/usr/bin/fish"}
        session.extra_clients.append(subprocess.Popen(
            ["kitty", "--config", "NONE", "-o", "confirm_os_window_close=0", "-o", "allow_remote_control=socket-only",
             "--listen-on", self.socket, "--class", name, "fish"],
            env=env, stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL, start_new_session=True))
        self.address = H.wait_for(lambda: next((c["address"] for c in session.hjson("clients") if c["class"] == name), None), name)
        H.wait_for(lambda: self.kitty("ls", check=False).returncode == 0, f"{name}: kitty")
        time.sleep(1)

    def kitty(self, *args, check=True):
        return subprocess.run(["kitty", "@", "--to", self.socket, *args], env=self.session.env(), text=True,
                              capture_output=True, check=check, timeout=10)

    def tab(self):
        windows = json.loads(self.kitty("ls").stdout)
        return next(tab["id"] for tab in windows[0]["tabs"] if tab["is_active"])

    def focus(self):
        self.session.hyprctl("dispatch", f'hl.dsp.focus({{ window = "address:{self.address}" }})')
        H.wait_for(lambda: self.session.hjson("activewindow").get("address") == self.address, f"foco en {self.name}")


def main() -> int:
    if not (shutil.which("fish") and shutil.which("kitty")):
        print("BLOCKED: hacen falta fish y kitty", file=sys.stderr)
        return 2
    with tempfile.TemporaryDirectory(prefix="czj", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        shell = session.shell_dir.resolve()
        shutil.copytree(H.REPO / "cortetsu/data", shell / "data")
        text = (shell / "shell.qml").read_text()
        text = text.replace("    ShellLifecycle {}\n", "    ShellLifecycle {}\n" + PRESS, 1)
        assert PRESS in text
        for line in ("import Quickshell.Io", 'import "services"'):
            if line not in text:
                text = line + "\n" + text
        (shell / "shell.qml").write_text(text)
        preferences = session.home / ".config/cortetsu/preferences.json"
        preferences.parent.mkdir(parents=True, exist_ok=True)
        preferences.write_text(json.dumps({"schema": 1, "longJobSeconds": 10}))
        try:
            session.start(outputs=3)
            link = session.home / ".local/share/fish/vendor_conf.d/cortetsu-long-jobs.fish"
            H.wait_for(link.is_symlink, "el enlace de Fish")
            first, second = session.headless()[:2]

            def told():
                return json.loads(session.ipc("longjobs", "told").stdout)

            away, here = Terminal(session, "lejos", first), Terminal(session, "delante", second)
            tab = away.tab()
            away.kitty("send-text", "--match", "recent:0", "sh -c 'sleep 10.5; exit 3'")
            # Pressed for real: Wayland lets a window ask for the focus only
            # after an input of its own, as whoever ran the command gave it.
            away.focus()
            session.tap(H.KEY_RETURN)
            time.sleep(0.5)
            away.kitty("launch", "--type=tab", "fish")
            H.wait_for(lambda: away.tab() != tab, "otra pestaña delante")
            here.focus()
            here.kitty("send-text", "--match", "recent:0", "sleep 10.2\r")
            H.wait_for(told, "el aviso", timeout=20)
            time.sleep(2)
            assert told() == ["sh falló"], told()
            assert session.focused_monitor() == second
            session.ipc("longjobs", "press", "Ir a la terminal")
            H.wait_for(lambda: session.hjson("activewindow").get("address") == away.address, "la ventana de la orden", timeout=5)
            assert session.focused_monitor() == first, session.focused_monitor()
            H.wait_for(lambda: away.tab() == tab, "la pestaña de la orden", timeout=5)
        finally:
            session.stop()
    print("PASS: una orden larga avisa solo sin foco y su botón vuelve a la pantalla, la ventana y la pestaña")
    return 0


if __name__ == "__main__":
    sys.exit(main())
