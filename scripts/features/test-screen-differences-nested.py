#!/usr/bin/env python3
"""Nested Hyprland: a narrow screen folds its Hub into «Más», and each screen its own wallpapers.

- on 720 pixels what does not fit is behind «Más», on 1280 nothing is: a click
  opens the list, the arrows and Enter open an application of it, Escape closes;
- a screen with a list of its own paints an image of that list and the other the
  general one; an image that is gone gives way to another of its list, a list
  with nothing falls back to the general wallpaper, and it all outlives a restart.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
from __future__ import annotations

import json
import os
import subprocess
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

SHOTS = os.environ.get("CORTETSU_RENDER_DIR")
COLOURS = {"general": "#2050c0", "mar/a": "#10a050", "mar/b": "#c03020"}
PROBE = '''
    IpcHandler {
        target: "screentest"
        function find(item: var, name: string): var {
            if (item?.objectName === name) return item;
            for (const child of item?.children ?? []) {
                const hit = find(child, name);
                if (hit) return hit;
            }
            return null;
        }
        function hubs(): string {
            const out = {};
            for (const screen of CortetsuScreens.screens) {
                const view = CortetsuShellState.forScreen(screen)?.cortetsuState?.bottomHub?.hubView;
                const more = view?.islands[5];
                const at = more?.mapToItem(null, more.width / 2, more.height / 2);
                out[screen.name] = { folded: view?.folded ?? null, more: more?.visible ? [at.x, at.y] : null };
            }
            return JSON.stringify(out);
        }
        function rows(): string {
            const popouts = CortetsuShellState.componentsFor(CortetsuShellState.forActive()?.modelData)?.popouts;
            return JSON.stringify({ open: popouts?.hasCurrent ? popouts.currentName : "", selected: popouts?.current?.selected ?? -1,
                rows: (popouts?.current?.rows ?? []).map(row => row.id) });
        }
        function lists(): string { return JSON.stringify([CortetsuWallpapers.ownLists, CortetsuWallpapers.picks, CortetsuWallpapers.picksLoaded, CortetsuWallpapers.listsState, CortetsuConfig.wallpaperRotation, CortetsuWallpapers.rotation.enabled, CortetsuWallpapers.list.length, CortetsuConfig.screens]); }
        function give(key: string, list: string): void {
            const screens = JSON.parse(JSON.stringify(CortetsuConfig.screens));
            screens[key] = { label: key, name: key, overrides: { "wallpaper.list": list } };
            CortetsuConfig.screens = screens;
            CortetsuConfig.save();
        }
    }
'''


def pixel(session: H.Session, name: str) -> tuple[int, int, int]:
    """The colour near the top of an output, clear of the Hub."""
    shot = session.base / f"{name}.ppm"
    subprocess.run(["grim", "-t", "ppm", "-o", name, str(shot)], env=session.env(), check=True, timeout=15)
    data = shot.read_bytes()
    _, size, _, body = data.split(b"\n", 3)
    width = int(size.split()[0])
    at = (120 * width + width // 2) * 3
    return tuple(body[at:at + 3])


def painted(session: H.Session, name: str) -> str:
    got = pixel(session, name)
    return min(COLOURS, key=lambda c: sum(abs(int(COLOURS[c][i * 2 + 1:i * 2 + 3], 16) - got[i]) for i in range(3)))


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="czd", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        shell = session.shell_dir.resolve() / "shell.qml"
        text = shell.read_text().replace("    ShellLifecycle {}\n", "    ShellLifecycle {}\n" + PROBE, 1)
        assert PROBE in text
        for line in ("import QtQuick", "import Quickshell.Io", 'import "modules"', 'import "services"'):
            if line not in text.splitlines():
                text = text.replace("\nShellRoot", f"\n{line}\nShellRoot", 1)
        shell.write_text(text)
        walls = session.home / "walls"
        for name, colour in COLOURS.items():
            (walls / name).parent.mkdir(parents=True, exist_ok=True)
            subprocess.run(["magick", "-size", "640x360", f"xc:{colour}", f"{walls / name}.png"], check=True)
        current = session.home / ".local/state/cortetsu/wallpaper/path.txt"
        current.parent.mkdir(parents=True)
        current.write_text(str(walls / "general.png"))
        preferences = session.home / ".config/cortetsu/preferences.json"
        preferences.parent.mkdir(parents=True, exist_ok=True)
        preferences.write_text(json.dumps({"schema": 1, "wallpaperDirectory": str(walls), "wallpaperRotation": "1d", "wallpaperDim": 0,
                                           "favouriteApps": [f"probe{i}" for i in range(6)]}))
        ask = lambda method, *args: session.ipc("screentest", method, *args).stdout  # noqa: E731
        state = lambda method: json.loads(ask(method) or "null") or {}  # noqa: E731
        try:
            session.start(outputs=3)
            wide, narrow = sorted(session.headless())[:2]
            session.hyprctl("eval", f'hl.monitor({{ output = "{narrow}", mode = "720x720", position = "auto-right", scale = 1 }})')
            H.wait_for(lambda: next(m for m in session.monitors() if m["name"] == narrow)["width"] == 720, "la pantalla estrecha")

            H.wait_for(lambda: state("hubs").get(narrow, {}).get("more"), "«Más» en la pantalla estrecha")
            hubs = H.settled(lambda: state("hubs"), "el reparto de los dos Hub")
            assert hubs[wide] == {"folded": [], "more": None} and "apps" in hubs[narrow]["folded"], hubs
            session.focus_monitor(narrow)
            place = next(m for m in session.monitors() if m["name"] == narrow)
            layer = next(layer for level in session.hjson("layers")[narrow]["levels"].values() for layer in level
                         if layer["namespace"] == "cortetsu-bottom-hub")
            at = [round(layer["x"] + hubs[narrow]["more"][0]), round(layer["y"] + hubs[narrow]["more"][1])]
            assert place["x"] <= at[0] < place["x"] + 720, (at, place, layer)
            session.click(*at)
            H.wait_for(lambda: state("rows")["open"] == "hubmore", "un clic abre «Más»")
            rows = H.settled(lambda: state("rows"), "las filas de «Más»")["rows"]
            assert len([row for row in rows if row.startswith("app:")]) == 6, rows
            if SHOTS:
                time.sleep(0.6)  # the popout has finished opening
                subprocess.run(["grim", "-o", narrow, f"{SHOTS}/hub-more.png"], env=session.env(), check=True, timeout=15)
            session.tap(H.KEY_DOWN)
            session.tap(H.KEY_DOWN)
            H.wait_for(lambda: state("rows")["selected"] == 1, "las flechas recorren «Más»")
            session.tap(H.KEY_ESC)
            H.wait_for(lambda: state("rows")["open"] == "", "Escape cierra «Más»")
            assert not session.launches.exists(), session.launches.read_text()
            session.click(*at)
            H.wait_for(lambda: state("rows")["open"] == "hubmore", "«Más» se abre otra vez")
            session.tap(H.KEY_DOWN)
            H.wait_for(lambda: state("rows")["selected"] == 0, "la primera fila")
            session.tap(H.KEY_RETURN)
            wanted = rows[0].removeprefix("app:").removesuffix(".desktop")
            H.wait_for(lambda: session.launches.exists() and wanted in session.launches.read_text(), f"Intro abre {wanted}")
            H.wait_for(lambda: state("rows")["open"] == "", "y cierra la lista")
            print("ok  «Más» en la pantalla estrecha, con ratón y teclado", flush=True)

            H.wait_for(lambda: painted(session, wide) == painted(session, narrow) == "general", "el fondo general en las dos")
            key = session.screen_key(narrow)
            ask("give", key, "folder:mar")
            H.wait_for(lambda: painted(session, narrow).startswith("mar/"), "su lista en la pantalla que la tiene")
            assert painted(session, wide) == "general", state("lists")
            first = painted(session, narrow)
            H.wait_for(lambda: "folder:mar" in preferences.read_text(), "la elección en el disco")
            session.restart_shell()
            H.wait_for(lambda: painted(session, narrow) == first and painted(session, wide) == "general", "los mismos fondos tras reiniciar")
            (walls / f"{first}.png").unlink()
            session.restart_shell()
            H.wait_for(lambda: painted(session, narrow) not in ("general", first), f"otra imagen de la lista cuando falta {first}")
            ask("give", key, "folder:nada")
            H.wait_for(lambda: painted(session, narrow) == "general", "sin imágenes en su lista, el fondo general")
            print("ok  cada pantalla con su lista de fondos", flush=True)

            log = (session.logs / "qs.log").read_text(errors="replace")
            bad = [line for line in log.splitlines() if any(w in line for w in ("TypeError", "ReferenceError", "Binding loop", "is not a type"))]
            assert not bad, "\n".join(bad[:12])
            assert not session.crash_reports(), "Quickshell cayó durante la prueba"
        except AssertionError:
            print(preferences.read_text()[:1500])
            print(ask("hubs"), ask("rows"), ask("lists"), (session.logs / "qs.log").read_text(errors="replace")[-2500:], sep="\n")
            raise
        finally:
            session.stop()
    print("PASS: a narrow screen folds its Hub into «Más», by mouse and keyboard; each screen paints its own list of wallpapers")
    return 0


if __name__ == "__main__":
    sys.exit(main())
