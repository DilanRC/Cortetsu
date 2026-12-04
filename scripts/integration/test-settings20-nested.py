#!/usr/bin/env python3
"""Settings 2.0 in a nested Hyprland: Overview preferences and per-screen
exceptions reach the real surfaces, and survive a shell restart.

    python3 scripts/integration/ws2_run.py --workspace 4 LOG -- \\
        python3 scripts/integration/test-settings20-nested.py [--shots DIR]
"""
from __future__ import annotations

import argparse
import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
import launcher_harness as H  # noqa: E402

FAILURES = ("TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a type")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--shots", type=Path)
    args = parser.parse_args()
    if not os.environ.get("WAYLAND_DISPLAY"):
        print("SKIP: requiere una sesión Wayland")
        return 0
    if missing := H.missing_tools():
        print(f"SKIP: faltan {', '.join(missing)}")
        return 0
    if args.shots:
        args.shots.mkdir(parents=True, exist_ok=True)

    def shot(session: H.Session, name: str, monitor: str) -> None:
        if args.shots and shutil.which("grim"):
            subprocess.run(["grim", "-o", monitor, str(args.shots / f"{name}.png")],
                           env=session.env(), check=False, timeout=20)

    with tempfile.TemporaryDirectory(prefix="cz20-settings-") as temporary:
        session = H.Session(Path(temporary))
        try:
            session.start()
            monitor = session.monitors()[0]
            name = monitor["name"]
            identity = f'{monitor.get("model", "")} {monitor.get("serial", "")}'.strip() or name
            # Two windows on workspace 1, one on 2.
            for ws in (1, 1, 2):
                session.hyprctl("dispatch", f'hl.dsp.focus({{ workspace = {ws} }})')
                subprocess.Popen(["kitty", "--config", "NONE", "--class", "cortetsu-qa", "sh", "-c", "sleep 600"],
                                 env=session.env(), stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL,
                                 start_new_session=True)
                H.wait_for(lambda: sum(c.get("class") == "cortetsu-qa" for c in session.hjson("clients") or [])
                           >= (1 if ws == 1 and not session.hjson("clients") else 0), "cliente")
                time.sleep(1.0)
            H.wait_for(lambda: sum(c.get("class") == "cortetsu-qa" for c in session.hjson("clients") or []) == 3,
                       "tres ventanas")
            session.hyprctl("dispatch", "hl.dsp.focus({ workspace = 1 })")

            # General: every window, large cards; this screen: only the active
            # workspace, icon previews, three workspaces in the Hub.
            prefs = session.home / ".config/cortetsu/preferences.json"
            prefs.parent.mkdir(parents=True, exist_ok=True)
            prefs.write_text(json.dumps({"schema": 1, "overview": {"cardSize": "large"},
                                         "screens": {identity: {"label": identity, "name": name, "overrides": {
                                             "overview.scope": "workspace", "overview.previews": "icon",
                                             "workspacesShown": 3}}}}))
            session.restart_shell()
            time.sleep(1.5)

            assert session.ipc("overview", "open").returncode == 0
            H.wait_for(lambda: session.ipc("overview", "isOpen").stdout.strip() == "true", "Overview abierto")
            time.sleep(1.2)
            state = next(e for e in json.loads(session.ipc("overview", "inspect").stdout) if e["screen"] == name)
            print("overview", state)
            assert state["scope"] == "workspace" and state["previews"] == "icon" and state["cardSize"] == "large", state
            assert state["cards"] == 2, f"solo las del escritorio activo: {state}"
            session.ipc("overview", "close")
            H.wait_for(lambda: session.ipc("overview", "isOpen").stdout.strip() == "false", "Overview cerrado")

            # A general change still applies where the screen has no exception.
            data = json.loads(prefs.read_text())
            data["overview"]["scope"] = "all"
            data["screens"][identity]["overrides"].pop("overview.scope")
            prefs.write_text(json.dumps(data))
            session.restart_shell()
            time.sleep(1.5)
            session.ipc("overview", "open")
            H.wait_for(lambda: session.ipc("overview", "isOpen").stdout.strip() == "true", "Overview abierto (2)")
            time.sleep(1.0)
            state = next(e for e in json.loads(session.ipc("overview", "inspect").stdout) if e["screen"] == name)
            print("overview", state)
            assert state["scope"] == "all" and state["cards"] == 3 and state["previews"] == "icon", state
            session.ipc("overview", "close")

            session.ipc("drawers", "settingsPage", "screens")
            time.sleep(2.0)
            session.ipc("drawers", "settingsPage", "overview")
            time.sleep(1.5)
            session.ipc("drawers", "settingsPage", "icons")
            time.sleep(2.0)

            log = (session.logs / "qs.log").read_text(errors="ignore")
            bad = [line for line in log.splitlines() if any(f in line for f in FAILURES)]
            assert not bad, "\n".join(bad[:20])
            print(f"PASS: Overview y excepciones por pantalla en Hyprland anidado ({identity})")
            return 0
        finally:
            session.stop()


if __name__ == "__main__":
    sys.exit(main())
