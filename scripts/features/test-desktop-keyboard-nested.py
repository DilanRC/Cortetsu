#!/usr/bin/env python3
"""Nested Hyprland: the desktop editor and the scenes page with the keyboard alone.

Two outputs at 1.25 and 2 (CORTETSU_TEST_SCALES changes them). On each one a
widget is chosen, moved, resized and hidden with keys, Tab walks the panel to
its last control and every stop is inside the screen, and Undo gives the
widget back. In Settings a scene is deleted from its button and the keyboard
stays on a neighbour. Closing returns it to the application.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
from __future__ import annotations

import json
import os
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

KEY_SPACE, KEY_KPPLUS, KEY_F6 = 57, 78, 64
PROBE = '''
    IpcHandler {
        target: "desktest"
        function add(type: string, screen: string): string { return DesktopWidgets.add(type, screen); }
        function save(label: string): string { return DesktopScenes.save(label); }
        function scenes(): string { return JSON.stringify(DesktopScenes.scenes.map(scene => scene.id)); }
        function items(): string { return JSON.stringify(DesktopWidgets.items); }
        function selected(): string { return DesktopWidgets.selected; }
        // The control with the keyboard in a window that has it, and where it is.
        function focus(): string {
            for (const ground of CortetsuGlass.grounds) {
                const window = ground.Window.window, item = ground.Window.activeFocusItem;
                if (!window?.active || !item) continue;
                const box = item.mapToItem(null, 0, 0, item.width, item.height);
                let row = "";
                for (let at = item; at; at = at.parent) if (/^scene/.test(at.objectName ?? "")) { row = at.objectName; break; }
                return JSON.stringify({ name: item.Accessible.name, stop: item.activeFocusOnTab, row,
                    x: box.x, y: box.y, w: box.width, h: box.height, width: window.width, height: window.height });
            }
            return "null";
        }
        function focusOn(name: string): bool {
            function find(item: var): var {
                if (item.objectName === name) return item;
                for (const child of item.children ?? []) { const found = find(child); if (found) return found; }
                return null;
            }
            for (const ground of CortetsuGlass.grounds) {
                const row = ground.Window.window ? find(ground.Window.window.contentItem) : null;
                if (!row) continue;
                const button = row.activeFocusOnTab ? row : row.nextItemInFocusChain(true);
                button.forceActiveFocus(Qt.TabFocusReason);
                return true;
            }
            return false;
        }
    }
'''


def main() -> int:
    os.environ.setdefault("CORTETSU_TEST_SCALES", "1.25,2")
    with tempfile.TemporaryDirectory(prefix="czd", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        shell = session.shell_dir.resolve()
        text = (shell / "shell.qml").read_text()
        text = text.replace("    ShellLifecycle {}\n", "    ShellLifecycle {}\n" + PROBE, 1)
        assert PROBE in text
        for line in ("import QtQuick", 'import "theme"', "import Quickshell.Io", 'import "modules"', 'import "services"'):
            if line not in text:
                text = line + "\n" + text
        (shell / "shell.qml").write_text(text)

        def call(method, *args):
            result = session.ipc("desktest", method, *args)
            assert result.returncode == 0, (method, result.stderr)
            return result.stdout.strip()

        def focus():
            # Nobody has it while a window is still opening.
            return json.loads(call("focus")) or {"name": "", "row": "", "stop": False}

        def item(name):
            return next(i for i in json.loads(call("items")) if i["id"] == name)

        def inside(at):
            return at["x"] >= -1 and at["y"] >= -1 and at["x"] + at["w"] <= at["width"] + 1 and at["y"] + at["h"] <= at["height"] + 1

        def typed():
            already = len(sink.read_bytes())
            session.tap(H.KEY_A)
            H.wait_for(lambda: len(sink.read_bytes()) > already, "el teclado vuelve a la aplicación", timeout=5)

        try:
            session.start(outputs=3)
            session.focus_monitor(session.headless()[0])
            sink = session.start_client()
            for output in session.headless()[:2]:
                session.focus_monitor(output)
                first, second = call("add", "clock", output), call("add", "memory", output)
                H.wait_for(lambda: item(second), "los widgets")
                session.ipc("drawers", "toggle", "desktopWidgets")
                H.wait_for(lambda: (at := focus()) and at["name"].startswith("Escritorio de"), f"editor en {output}")
                time.sleep(0.4)

                # The last one added is the chosen one.
                assert call("selected") == second
                session.chord(H.KEY_LEFTSHIFT, H.KEY_TAB)
                H.wait_for(lambda: call("selected") == first, "Mayús+Tab elige el primero")
                before = item(first)
                for _ in range(4):
                    session.tap(H.KEY_RIGHT)
                    session.tap(H.KEY_DOWN)
                H.wait_for(lambda: item(first)["cx"] != before["cx"] and item(first)["cy"] != before["cy"], "las flechas lo mueven")
                session.tap(KEY_KPPLUS)
                H.wait_for(lambda: item(first)["size"] != before["size"], "+ lo agranda")
                session.tap(H.KEY_TAB)
                H.wait_for(lambda: call("selected") == second, "Tab elige el segundo")

                # Past the last one Tab walks the panel, all of it, and comes back.
                names = []
                for _ in range(60):
                    session.tap(H.KEY_TAB)
                    time.sleep(0.08)
                    at = focus()
                    if at["name"].startswith("Escritorio de"):
                        break
                    assert at["stop"] and at["name"], f"parada sin nombre en {output}: {at}"
                    assert inside(at), f"control fuera de {output}: {at}"
                    names.append(at["name"])
                else:
                    raise AssertionError(f"Tab no vuelve al escritorio: {names}")
                assert len(names) > 8 and any("Ocultar" in name for name in names), names

                # Hidden and shown again without the pointer.
                session.tap(KEY_F6)
                for _ in range(20):
                    if "Ocultar" in focus()["name"]:
                        break
                    session.tap(H.KEY_TAB)
                    time.sleep(0.08)
                session.tap(KEY_SPACE)
                H.wait_for(lambda: item(second).get("hidden"), "ocultar con la barra espaciadora")
                session.tap(KEY_SPACE)
                H.wait_for(lambda: not item(second).get("hidden"), "mostrarlo otra vez")

                # Removed from its own button: the keyboard stays in the panel.
                session.ipc("desktest", "focusOn", "desktopEditorRemove")
                session.chord(H.KEY_LEFTSHIFT, H.KEY_TAB) if "Quitar" not in focus()["name"] else None
                H.wait_for(lambda: "Quitar" in focus()["name"], "foco en Quitar")
                session.tap(KEY_SPACE)
                H.wait_for(lambda: second not in call("items"), "widget quitado")
                H.wait_for(lambda: (at := focus()) and at["stop"] and "Quitar" not in at["name"], "el foco sigue en algo")
                session.chord(29, 44)
                H.wait_for(lambda: second in call("items"), "Ctrl+Z lo devuelve")
                session.tap(H.KEY_ESC)
                H.wait_for(lambda: session.ipc("drawers", "isOpen", "desktopWidgets").stdout.strip() == "0", "editor cerrado")
                if output == session.headless()[0]:
                    typed()

            # The scenes page: three scenes, the middle one deleted from the keyboard.
            session.focus_monitor(session.headless()[0])
            ids = [call("save", label) for label in ("Trabajo", "Juego", "Cine")]
            assert len(set(ids)) == 3 and all(ids), ids
            session.ipc("drawers", "settingsPage", "background")
            H.wait_for(lambda: call("focusOn", f"scene-{ids[1]}") == "true", "página de escenas")
            H.wait_for(lambda: focus()["row"] == f"scene-{ids[1]}", "foco en la escena")
            session.tap(H.KEY_RETURN)
            H.wait_for(lambda: call("focusOn", "sceneRemove") == "true" and focus()["row"] == "sceneRemove", "Borrar a la vista")
            session.tap(KEY_SPACE)
            H.wait_for(lambda: focus()["name"].startswith("Confirmar"), "pide confirmar")
            session.tap(KEY_SPACE)
            H.wait_for(lambda: ids[1] not in call("scenes"), "escena borrada")
            at = H.wait_for(lambda: (now := focus()) and now["stop"] and now["row"] != "sceneRemove" and now, "el foco pasa a un vecino")
            assert inside(at), at
            print("tras borrar:", at["name"], at["row"])
            # In a text field the first Escape leaves the field.
            if at["row"] == "sceneImport":
                session.tap(H.KEY_ESC)
                time.sleep(0.2)
            session.tap(H.KEY_ESC)
            H.wait_for(lambda: session.ipc("drawers", "isOpen", "settings").stdout.strip() == "0", "Ajustes cerrado")

            typed()
            log = (session.logs / "qs.log").read_text()
            bad = [l for l in log.splitlines() if any(w in l for w in ("TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a type"))]
            assert not bad, bad
        finally:
            session.stop()
    print(f"PASS: con {os.environ['CORTETSU_TEST_SCALES']}, el editor y las escenas se manejan solo con el teclado")
    return 0


if __name__ == "__main__":
    sys.exit(main())
