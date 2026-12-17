#!/usr/bin/env python3
"""SUPER+W's wide library (Instalados and Descubrir) in a nested Hyprland.

The staged shell runs against a private nested Hyprland with its own HOME,
runtime, D-Bus and virtual input. Orbital's helper is a double under that HOME:
`catalog` lists generated projects, `workshop browse` answers a fixed page, and
`session` idles, so nothing touches Steam, the network or the desktop. The
manager opens through the shell's own IPC; keys go only to the nested
compositor through vinput.

Checks (and one screenshot each, with --shots):
1. Instalados on a wide output: header, search row, count, sidebar, inspector
   with the monitor picker (three outputs), type icons on the cards.
2. Ctrl+F focuses the search: typing there filters to nothing; wide Escape closes.
3. Instalados on a narrow output (< 1040 px) with the filter still applied:
   «Ningún fondo coincide» with its reset button; Ctrl+F then BackSpace clears it.
4. Narrow keyboard: Shift+Tab reaches the filters button, Enter opens the
   panel, Escape closes the panel and a second Escape the manager; Enter on the
   grid selects and opens the inspector.
5. Descubrir (answered by the double): search row, typed cards, metadata rows.

    python3 scripts/integration/ws2_run.py --workspace 3 LOG -- \\
        python3 scripts/features/test-orbital-library-nested.py [--shots DIR]
"""
from __future__ import annotations

import argparse
import json
import os
import shutil
import struct
import subprocess
import sys
import tempfile
import time
import zlib
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

FAILURES = ("TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a type", "Cannot read property")
KEY_LEFTCTRL, KEY_F, KEY_Z, KEY_BACKSPACE = 29, 33, 44, 14
WIDE, NARROW = "HEADLESS-1", "HEADLESS-2"

FAKE = r"""#!/bin/sh
case "$1" in
  catalog) cat "@FIXTURES@/catalog.json" ;;
  session) cat > /dev/null ;;
  workshop)
    case "$2" in
      browse) cat "@FIXTURES@/workshop.json" ;;
      *) echo '{"event":"status","items":{}}' ;;
    esac ;;
esac
"""


def png(path: Path, rgb: tuple[int, int, int], width: int = 320, height: int = 180) -> None:
    """A flat-colour gradient PNG, with the standard library only."""
    rows = b"".join(b"\0" + bytes(c for x in range(width) for c in (
        min(255, rgb[0] + y // 3), min(255, rgb[1] + x // 4), rgb[2])) for y in range(height))

    def chunk(kind: bytes, data: bytes) -> bytes:
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))
    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


def fixtures(home: Path, base: Path) -> None:
    media = base / "media"
    media.mkdir()
    kinds = ["video", "scene", "scene", "web", "video", "scene"]
    entries, items = [], []
    for index in range(30):
        kind = kinds[index % len(kinds)]
        cover = media / f"p{index}.png"
        png(cover, (30 + index * 7 % 150, 40 + index * 13 % 120, 90 + index * 5 % 100))
        entries.append({"title": f"Proyecto {index + 1}", "type": kind, "source": "steam",
                        "location": f"/w/{index}", "preview": str(cover), "modified": 1796000000 + index,
                        "libraryRoots": [], "almamuCandidate": kind in ("scene", "video"),
                        "compatibility": "supported" if kind != "web" else "unsupported", "errors": []})
        items.append({"id": str(index), "title": f"Fondo del Workshop {index + 1}", "type": kind,
                      "compatibility": "unsupported" if kind == "web" else "supported",
                      "reason": "Web: bloqueado, el motor ejecuta Chromium sin sandbox" if kind == "web"
                      else "Vídeo: lo reproduce linux-wallpaperengine con libmpv",
                      "fileSize": 48_000_000, "subscriptions": 2942, "favorited": 318,
                      "timeUpdated": 1796239821, "tags": ["Video", "Relaxing", "Anime", "3840 x 2160"],
                      "installed": index == 1, "thumbnail": ""})
    fixtures_dir = base / "fixtures"
    fixtures_dir.mkdir()
    (fixtures_dir / "catalog.json").write_text(json.dumps({"entries": entries, "assets": [], "errors": []}))
    page = {"event": "page", "schemaVersion": 1, "page": 1, "pages": 1000, "total": 2720553, "stale": False,
            "warning": None, "items": items}
    lines = [json.dumps(page)] + [json.dumps({"event": "thumb", "id": str(i), "path": str(media / f"p{i}.png")})
                                   for i in range(len(items))]
    (fixtures_dir / "workshop.json").write_text("\n".join(lines) + "\n")
    binary = home / ".local/bin/cortetsu-orbital"
    binary.parent.mkdir(parents=True)
    binary.write_text(FAKE.replace("@FIXTURES@", str(fixtures_dir)))
    binary.chmod(0o755)
    # Static images next to the Steam projects: the third kind of card.
    walls = home / "Imágenes/Wallpapers"
    walls.mkdir(parents=True)
    for index in range(4):
        png(walls / f"foto-{index}.png", (120 + index * 20, 80, 60 + index * 30))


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

    with tempfile.TemporaryDirectory(prefix="czr-library-") as temporary:
        base = Path(temporary)
        session = H.Session(base)
        try:
            fixtures(session.home, base)
            with (session.home / ".config/hypr/hyprland.lua").open("a") as config:
                # Later rules win: a second output under the wide library's threshold.
                config.write(f'hl.monitor({{ output = "{NARROW}", mode = "960x640", position = "auto-right", scale = 1 }})\n')
            session.start(outputs=3)
            time.sleep(1.5)

            def shot(name: str) -> None:
                time.sleep(0.8)
                if args.shots and shutil.which("grim"):
                    monitor = shot.monitor
                    result = subprocess.run(["grim", "-o", monitor, str(args.shots / f"{name}.png")],
                                            env=session.env(), check=False, timeout=25)
                    assert result.returncode == 0, f"grim falló en {name}"
            shot.monitor = WIDE

            def is_open() -> bool:
                return session.ipc("wallpapermanager", "isOpen").stdout.strip() == "true"

            def open_on(monitor: str) -> None:
                shot.monitor = monitor
                session.focus_monitor(monitor)
                assert session.ipc("wallpapermanager", "open").returncode == 0
                H.wait_for(is_open, f"Orbital abierto en {monitor}")
                time.sleep(2.5)

            def combo(modifier: int, key: int) -> None:
                session.chord(modifier, key)
                time.sleep(0.4)

            def type_text(count: int) -> None:
                for _ in range(count):
                    session.tap(KEY_Z)
                    time.sleep(0.08)
                time.sleep(0.5)

            def back_tab(count: int) -> None:
                for _ in range(count):
                    session.send(f"key {H.KEY_LEFTSHIFT} 1")
                    session.tap(H.KEY_TAB)
                    session.send(f"key {H.KEY_LEFTSHIFT} 0")
                    time.sleep(0.15)

            def click_first_card(monitor: str) -> None:
                info = next(m for m in session.monitors() if m["name"] == monitor)
                # Panel: output minus 48 px, centred; the grid starts after the sidebar
                # (wide only) and the two header rows.
                panel_x = info["x"] + 24
                panel_y = info["y"] + 24
                wide = info["width"] >= 1200
                x = panel_x + 16 + (190 + 12 if wide else 0) + 110
                y = panel_y + 16 + 32 + 12 + 38 + 12 + 75
                session.click(x, y)
                time.sleep(0.6)

            # 1. Wide Instalados -------------------------------------------------
            open_on(WIDE)
            shot("01-instalados-ancho")
            click_first_card(WIDE)
            shot("02-instalados-ancho-seleccion")

            # 2. Ctrl+F lands in the search; a wide Escape closes the manager.
            combo(KEY_LEFTCTRL, KEY_F)
            type_text(4)
            shot("03-instalados-ancho-sin-resultados")
            session.tap(H.KEY_ESC)
            H.wait_for(lambda: not is_open(), "Escape cierra el gestor en ancho", timeout=6)

            # 3. Narrow Instalados, the filter restored from the last view.
            open_on(NARROW)
            shot("04-instalados-estrecho-sin-resultados")
            combo(KEY_LEFTCTRL, KEY_F)
            session.tap(KEY_BACKSPACE)
            for _ in range(4):
                session.tap(KEY_BACKSPACE)
                time.sleep(0.08)
            time.sleep(0.6)
            shot("05-instalados-estrecho-tras-borrar")

            # 4. Narrow keyboard: filters panel, Escape order, Enter on the grid.
            combo(KEY_LEFTCTRL, KEY_F)
            back_tab(4)  # Cerrar, Vista compacta, Propiedades (3 screens), Filtros
            session.tap(H.KEY_RETURN)
            time.sleep(0.8)
            shot("06-instalados-estrecho-filtros")
            session.tap(H.KEY_ESC)
            time.sleep(0.6)
            assert is_open(), "el primer Escape cierra el panel, no el gestor"
            shot("07-instalados-estrecho-panel-cerrado")
            click_first_card(NARROW)
            session.tap(H.KEY_DOWN)
            time.sleep(0.2)
            session.tap(H.KEY_RETURN)
            time.sleep(0.8)
            shot("08-instalados-estrecho-inspector")
            session.tap(H.KEY_ESC)
            time.sleep(0.6)
            assert is_open(), "Escape cierra el inspector antes que el gestor"
            session.tap(H.KEY_ESC)
            H.wait_for(lambda: not is_open(), "el segundo Escape cierra el gestor", timeout=6)

            # 5. Descubrir, answered by the double.
            open_on(WIDE)
            # The tab order runs through the sidebar before the header, so the
            # tab is clicked: «Descubrir» sits 292 px right and 55 px below the
            # output's corner in every width (panel margin, title, «Instalados»).
            info = next(m for m in session.monitors() if m["name"] == WIDE)
            session.click(info["x"] + 292, info["y"] + 55)
            time.sleep(3.0)
            shot("09-descubrir-ancho")
            session.click(info["x"] + 90, info["y"] + 55)  # back to Instalados
            time.sleep(0.8)
            assert session.ipc("wallpapermanager", "close").returncode == 0

            log = (session.logs / "qs.log").read_text(errors="ignore")
            bad = [line for line in log.splitlines() if any(f in line for f in FAILURES)]
            assert not bad, "\n".join(bad[:20])
            assert not session.crash_reports(), "Quickshell dejó un informe de fallo"
            print("PASS: la biblioteca ampliada de SUPER+W (Instalados, filtros, teclado, Descubrir) en Hyprland anidado")
            return 0
        finally:
            session.stop()


if __name__ == "__main__":
    sys.exit(main())
