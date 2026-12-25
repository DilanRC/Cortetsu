#!/usr/bin/env python3
"""A network that asks to sign in says it once, and its button opens the page NetworkManager checks.

The real Connectivity.qml and notification server, on a bus of their own. What
says how the network is, `busctl` towards the system and the browser are doubles.
Needs dbus-run-session.
"""
import os
import shutil
import signal
import subprocess
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
PAGE = "http://ping.archlinux.org/nm-check.txt"
SHELL = """import QtQuick
import Quickshell
import Quickshell.Io
import "services"

ShellRoot {
    // As the Hub and ServiceLoader do.
    readonly property var used: [Connectivity, Notifs]
    IpcHandler {
        target: "test"
        function network(state: string): void { ConnectivityWifi.connectivity = state; }
        function label(): string { return Connectivity.internetLabel; }
        function notices(): string { return Notifs.list.map(notice => `${notice.summary}|${notice.body}|${notice.actions.map(action => action.text)}`).join("\\n"); }
        function press(): void { Notifs.list[0].actions[0].invoke(); }
        function told(): string { return CortetsuToaster.toasts.map(toast => toast.title).join("\\n"); }
    }
}
"""
WIFI = """pragma Singleton
import QtQuick
QtObject {
    property string connectivity: "unknown"
    property var active: ({ ssid: "Aeropuerto <b>Gratis</b>", strength: 60 })
    property var activeNetwork: null
    property var operation: ({ kind: "", state: "idle", target: {} })
}
"""


def main() -> int:
    if not shutil.which("dbus-run-session"):
        print("BLOCKED: falta dbus-run-session", file=sys.stderr)
        return 2
    with tempfile.TemporaryDirectory(prefix="cortetsu-portal-") as temporary:
        base = Path(temporary)
        home, shell, binaries = base / "home", base / "shell", base / "bin"
        (home / ".config/cortetsu").mkdir(parents=True)
        (home / ".config/cortetsu/preferences.json").write_text('{"schema": 1}')
        (base / "run").mkdir(mode=0o700)
        binaries.mkdir()
        answer = base / "answer"
        answer.write_text(f'{{"type":"s","data":"{PAGE}"}}\n')
        for name, body in (("busctl", f'[ "$1" = --user ] && exec /usr/bin/busctl "$@"\ncase "$*" in *ConnectivityCheckUri) ;; *) exit 1;; esac\necho "$*" >> "{base}/asked"\ncat "{answer}"'),
                           ("cortetsu-launch-persistent", f'while [ "$1" != "--" ]; do shift; done; shift\necho "$*" >> "{base}/opened"')):
            (binaries / name).write_text(f"#!/bin/sh\n{body}\n")
            (binaries / name).chmod(0o755)
        for name in ("modules", "components", "services", "theme", "assets", "utils"):
            shutil.copytree(ROOT / name, shell / name)
        (shell / "services/ConnectivityWifi.qml").write_text(WIFI)
        (shell / "shell.qml").write_text(SHELL)
        env = {"PATH": f"{binaries}:/usr/bin", "LANG": "C.UTF-8", "HOME": str(home), "XDG_RUNTIME_DIR": str(base / "run"),
               "QT_QPA_PLATFORM": "offscreen", "QS_DISABLE_CRASH_HANDLER": "1"}
        output = base / "qs.log"

        def ask(*arguments):
            return subprocess.run(["quickshell", "ipc", "-p", str(shell / "shell.qml"), "call", "test", *arguments],
                                  env=env, check=True, text=True, capture_output=True, timeout=10).stdout.strip()

        def lines(name):
            path = base / name
            return path.read_text().splitlines() if path.exists() else []

        def wait(ready, what):
            end = time.monotonic() + 12
            while not ready():
                assert time.monotonic() < end, f"{what}\n{output.read_text()[-3000:]}"
                time.sleep(0.05)

        process = subprocess.Popen(["dbus-run-session", "--", "quickshell", "-p", str(shell / "shell.qml"), "--no-color"], env=env,
                                   stdout=output.open("w"), stderr=subprocess.STDOUT, start_new_session=True)
        try:
            wait(lambda: "Configuration Loaded" in output.read_text(), "the shell")
            assert ask("notices") == ""
            for state in ("none", "limited", "full"):
                ask("network", state)
            # For an instant, while it connects: not a network to sign in to.
            ask("network", "portal")
            ask("network", "full")
            time.sleep(2.2)
            assert ask("notices") == "" and not lines("asked"), ask("notices")

            ask("network", "portal")
            wait(lambda: ask("notices"), "the notice")
            time.sleep(2)
            said = ask("notices")
            assert said.count("Esta red pide iniciar sesión") == 1 and said.endswith("|Abrir la página"), said
            assert "Aeropuerto" in said and ask("label") == "Portal cautivo", said
            assert not lines("asked") and not lines("opened"), "nothing opens by itself"

            ask("press")
            wait(lambda: lines("opened"), "the page")
            assert lines("opened") == [f"xdg-open {PAGE}"], lines("opened")

            # What is not a page is not opened.
            answer.write_text('{"type":"s","data":"file:///etc/passwd"}\n')
            ask("network", "full")
            ask("network", "portal")
            wait(lambda: ask("notices").count("Esta red") >= 1, "the notice again")
            ask("press")
            wait(lambda: "No se pudo abrir la página" in ask("told"), "saying that it cannot")
            assert len(lines("opened")) == 1, lines("opened")
            for bad in ("TypeError", "ReferenceError", "is not a type"):
                assert bad not in output.read_text(), output.read_text()[-3000:]
        finally:
            os.killpg(process.pid, signal.SIGTERM)
            process.wait(10)
    print("PASS: la red que pide iniciar sesión avisa una vez y su botón abre la página que comprueba NetworkManager")
    return 0


if __name__ == "__main__":
    sys.exit(main())
