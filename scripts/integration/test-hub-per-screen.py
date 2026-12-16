#!/usr/bin/env python3
"""Hub Next: two monitors with their own Hub density and shape, in a nested Hyprland.

With the real shell on two headless outputs:

- one screen has `hub.density` compact and `hub.shape` band of its own, the
  other follows the general choice; each Hub has its own thickness and shape,
  the compositor reserves that thickness on that output only, and the drawer
  panels (read through `miniOsd placement`) stand clear of that screen's Hub;
- the general choice is then turned round: the screen with exceptions keeps
  them and the other follows;
- a toast grows the Hub's window on its inner side and the reserved zone does
  not change with it (HubToasts.qml);
- `bottomHub` and `customDock` answer to exactly the IPC functions they had
  before they moved to HubIpc.qml.

    python3 scripts/integration/ws2_run.py --workspace 3 LOG -- \\
        python3 scripts/integration/test-hub-per-screen.py
"""
from __future__ import annotations

import json
import os
from pathlib import Path
import re
import signal
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parent))
import launcher_harness as H  # noqa: E402

FAILURES = ("TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a type")
COMPACT = 46
IPC = {
    "bottomHub": {
        "toggle", "show", "hide", "isShown", "trayIcons", "setAnchor", "setOffset", "notificationsButton",
        "batteryButton", "trayButton", "apps", "appButton", "inspect", "launcher", "anchor", "clearAnchor",
        "editMode", "editTarget", "editSave", "editCancel", "editState", "anchors", "notifications",
        "quickSettings", "control", "closeControl", "detachedControl",
    },
    "customDock": {"toggle", "show", "hide", "isShown", "launcher", "emoji"},
}


def ipc_surface(session: H.Session) -> dict[str, set[str]]:
    out = subprocess.run(["qs", "ipc", "-p", str(session.shell_dir), "show"], text=True, capture_output=True,
                         env=session.env(), timeout=10, check=True).stdout
    found: dict[str, set[str]] = {}
    target = ""
    for line in out.splitlines():
        if match := re.match(r"target (\S+)", line):
            target = match.group(1)
        elif (match := re.match(r"\s+function (\w+)\(", line)) and target in IPC:
            found.setdefault(target, set()).add(match.group(1))
    return found


def monitor(session: H.Session, name: str) -> dict:
    return next(m for m in session.monitors() if m["name"] == name)


def key_of(entry: dict) -> str:
    identity = f"{entry.get('model', '').strip()} {entry.get('serial', '').strip()}".strip()
    return identity or entry["name"]


def hub(session: H.Session, name: str) -> dict:
    data = json.loads(session.ipc("bottomHub", "inspect").stdout or "[]")
    return next((entry for entry in data if entry["screen"] == name), {})


def hub_layer(session: H.Session, name: str) -> dict:
    levels = ((session.hjson("layers") or {}).get(name) or {}).get("levels", {}).values()
    return next((layer for level in levels for layer in level if layer.get("namespace") == "cortetsu-bottom-hub"), {})


def panels_reserve(session: H.Session, name: str) -> float:
    session.focus_monitor(name)
    placement = json.loads(session.ipc("miniOsd", "placement").stdout or "null") or {}
    return (placement.get("reserved") or {}).get("bottom", -1)


def rewrite_preferences(session: H.Session, change) -> None:
    preferences = session.home / ".config/cortetsu/preferences.json"
    os.killpg(session.shell.pid, signal.SIGTERM)
    session.shell.wait(10)
    data = json.loads(preferences.read_text()) if preferences.exists() else {"schema": 1}
    change(data)
    preferences.parent.mkdir(parents=True, exist_ok=True)
    preferences.write_text(json.dumps(data))
    session.start_shell()


def expect(session: H.Session, name: str, thickness: int, banded: bool, extra: int, what: str) -> None:
    def matches() -> bool:
        state = hub(session, name)
        return (state.get("thickness") == thickness and state.get("banded") is banded
                and monitor(session, name)["reserved"][3] == thickness + extra)
    try:
        H.wait_for(matches, what)
    except AssertionError:
        raise AssertionError(f"{what}: {hub(session, name)} reservado={monitor(session, name)['reserved']}") from None
    print(f"ok  {what}: {name} grosor {thickness}, {'banda' if banded else 'islas'}, "
          f"zona {monitor(session, name)['reserved'][3]}", flush=True)


def main() -> int:
    if not os.environ.get("WAYLAND_DISPLAY"):
        print("SKIP: requiere una sesión Wayland para anidar Hyprland")
        return 0
    if missing := H.missing_tools():
        print(f"SKIP: faltan {', '.join(missing)}")
        return 0
    with tempfile.TemporaryDirectory(prefix="cz4-hubscreens-") as temporary:
        session = H.Session(Path(temporary))
        try:
            session.start(outputs=3)
            own, follows = sorted(session.headless())[:2]
            assert ipc_surface(session) == IPC, ipc_surface(session)
            print("ok  contrato IPC de bottomHub y customDock sin cambios", flush=True)

            H.wait_for(lambda: hub(session, own).get("thickness", 0) > COMPACT, "Hub normal al arrancar")
            standard = hub(session, own)["thickness"]
            # What an output reserves at the bottom beyond the Hub's thickness
            # (its edge margin and the frame); the same for both densities.
            extra = H.settled(lambda: monitor(session, own)["reserved"][3], "zona reservada al arrancar") - standard

            def give_exceptions(data: dict) -> None:
                entry = monitor(session, own)
                data["screens"] = {key_of(entry): {"label": own, "name": own,
                                   "overrides": {"hub.density": "compact", "hub.shape": "band"}}}
            rewrite_preferences(session, give_exceptions)
            expect(session, own, COMPACT, True, extra, "excepción propia")
            expect(session, follows, standard, False, extra, "sigue lo general")
            compact_reserve, standard_reserve = panels_reserve(session, own), panels_reserve(session, follows)
            assert compact_reserve > 0 and standard_reserve - compact_reserve == standard - COMPACT, \
                f"paneles: {own} reserva {compact_reserve}, {follows} reserva {standard_reserve}"
            print(f"ok  los paneles reservan {compact_reserve} en {own} y {standard_reserve} en {follows}", flush=True)

            def turn_round(data: dict) -> None:
                data["variants"] = {"schema": 1, "choices": {"bar": "compact", "hub": "band"}}
                for entry in data["screens"].values():
                    entry["overrides"].update({"hub.density": "standard", "hub.shape": "islands"})
            rewrite_preferences(session, turn_round)
            expect(session, own, standard, False, extra, "excepción a la inversa")
            expect(session, follows, COMPACT, True, extra, "sigue lo general a la inversa")
            saved = json.loads((session.home / ".config/cortetsu/preferences.json").read_text())
            stored = [entry["overrides"] for entry in saved["screens"].values()]
            assert stored == [{"hub.density": "standard", "hub.shape": "islands"}], stored

            session.focus_monitor(own)
            before = H.settled(lambda: hub_layer(session, own).get("h"), "alto del Hub sin avisos")
            zone = monitor(session, own)["reserved"]
            session.ipc("toaster", "info", "Hub Next", "\n".join(["Un aviso de varias líneas"] * 6), "info")
            H.wait_for(lambda: hub_layer(session, own).get("h", 0) > before, "la ventana del Hub crece con un aviso")
            grown = H.settled(lambda: hub_layer(session, own).get("h"), "alto del Hub con el aviso", timeout=8)
            assert monitor(session, own)["reserved"] == zone, (zone, monitor(session, own)["reserved"])
            print(f"ok  un aviso lleva la ventana del Hub de {before} a {grown} px sin cambiar la zona", flush=True)

            log = (session.logs / "qs.log").read_text(errors="replace")
            bad = [line for line in log.splitlines() if any(marker in line for marker in FAILURES)]
            assert not bad, "\n".join(bad[:12])
            assert not session.crash_reports(), "Quickshell cayó durante la prueba"
        finally:
            session.stop()
    print("PASS: cada pantalla tiene su densidad y su forma de Hub, con la elección general como reserva; "
          "los avisos y el IPC siguen igual fuera de BottomHub.qml")
    return 0


if __name__ == "__main__":
    sys.exit(main())
