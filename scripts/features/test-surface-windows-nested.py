#!/usr/bin/env python3
"""Nested Hyprland: Hardware, the Center and the rest are normal windows, and Claude can be pinned.

They stay open over each other, with the launcher and on another workspace;
opening one again raises it; Escape and the window manager close it and it
opens again. Each fills its window up to Hyprland's border. Pinned, Claude keeps what was being written, sits in its corner on
every workspace and no other surface closes it. The pinned sound popout stays
when the pointer leaves.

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

WINDOWS = {"hardware": "Hardware de Cortetsu", "center": "Centro de Cortetsu",
           "keyboards": "Atajos y teclados de Cortetsu", "cheatsheet": "Hoja de atajos de Cortetsu",
           "wallpapermanager": "Orbital de Cortetsu"}
CLAUDE = "Claude de Cortetsu"
SHOTS = os.environ.get("CORTETSU_RENDER_DIR")
PROBE = '''
    IpcHandler {
        target: "windowstest"
        function find(item: var, name: string): var {
            if (item?.objectName === name) return item;
            for (const child of item?.children ?? []) {
                const hit = find(child, name);
                if (hit) return hit;
            }
            return null;
        }
        function popouts(): var { return CortetsuShellState.componentsFor(CortetsuShellState.forActive()?.modelData)?.popouts ?? null; }
        function popout(): string { return popouts()?.hasCurrent ? popouts().currentName : ""; }
        // Centre of the pin of the open popout, in layout coordinates.
        function pinButton(): string {
            const button = find(popouts(), "popoutPin");
            if (!button?.visible) return "null";
            const at = button.mapToItem(null, button.width / 2, button.height / 2);
            const screen = CortetsuShellState.forActive().modelData;
            return JSON.stringify([Math.round(screen.x + at.x), Math.round(screen.y + at.y)]);
        }
        // The window that has the keyboard: the compositor may call one active and not give it.
        function keyboard(): string { return CortetsuGlass.grounds.map(ground => ground.Window.window).find(window => window?.active && window.title)?.title ?? ""; }
        // A launcher, which has no title.
        function launcherKeyboard(): bool { return CortetsuHypr.keyboardLayer?.contentItem.Window.active ?? false; }
        // The ground of each window: where it is in it and how it is drawn.
        function grounds(): string {
            const found = {};
            for (const ground of CortetsuGlass.grounds) {
                const window = ground.Window.window;
                const area = ground.width * ground.height;
                if (!window?.title || !ground.visible || area <= (found[window.title]?.area ?? 0)) continue;
                const at = ground.mapToItem(null, 0, 0);
                found[window.title] = { area, box: [at.x, at.y, ground.width - window.width, ground.height - window.height],
                    radius: ground.radius, frame: ground.hairline || ground.marks || ground.shadowAlpha > 0 };
                // Orbital's library draws its own ground over that one.
                const library = find(window.contentItem, "orbitalLibrary");
                if (library?.item) found[window.title].library = [library.width - window.width, library.height - window.height];
            }
            return JSON.stringify(found);
        }
        function draft(): string { return CortetsuClaude.draft; }
        function write(text: string): void { CortetsuClaude.draft = text; }
    }
'''


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="czs", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        shell = session.shell_dir.resolve()
        text = (shell / "shell.qml").read_text()
        text = text.replace("    ShellLifecycle {}\n", "    ShellLifecycle {}\n" + PROBE, 1)
        assert PROBE in text
        for line in ("import QtQuick", 'import "theme"', "import Quickshell.Io", 'import "modules"', 'import "services"'):
            if line not in text:
                text = line + "\n" + text
        (shell / "shell.qml").write_text(text)

        def client(title):
            return next((c for c in session.hjson("clients") or [] if c["title"] == title), None)

        def call(target, method):
            result = session.ipc(target, method)
            assert result.returncode == 0, (target, method, result.stderr)
            return result.stdout.strip()

        def fills(title):
            # Like any application: up to the edge of the window, square, so
            # that Hyprland rounds it, and with no frame of its own inside.
            def ground():
                return json.loads(call("windowstest", "grounds")).get(title)
            got = H.settled(ground, f"el fondo de {title}")
            assert (got["box"], got["radius"], got["frame"]) == ([0, 0, 0, 0], 0, False), (title, got)
            if title == WINDOWS["wallpapermanager"]:
                H.wait_for(lambda: ground().get("library") == [0, 0], "la biblioteca de Orbital llena la ventana", timeout=8)

        def shot(name):
            if SHOTS:
                time.sleep(1)
                subprocess.run(["grim", "-o", session.headless()[0], f"{SHOTS}/{name}.png"], env=session.env(), check=True, timeout=20)

        def focused():
            return (session.hjson("activewindow") or {}).get("title")

        try:
            session.start(outputs=2)
            output = session.headless()[0]
            session.focus_monitor(output)
            area = session.area(next(m for m in session.monitors() if m["name"] == output))
            home = session.hjson("activeworkspace")["id"]

            for target, title in WINDOWS.items():
                call(target, "open")
                H.wait_for(lambda: client(title), title)
                fills(title)
                shot(target)
            assert all(client(t)["floating"] for t in WINDOWS.values()), "float where they open"
            assert all(client(t) for t in WINDOWS.values()), "none closes another"

            # The launcher is still an overlay: it opens over them and closes alone.
            call("bottomHub", "launcher")
            H.wait_for(session.launcher_open, "el launcher")
            assert all(client(t) for t in WINDOWS.values()), "the launcher closes no window"
            call("bottomHub", "launcher")
            H.wait_for(lambda: not session.launcher_open(), "el launcher cerrado")

            # Asked for again, the first one comes to the front of the last.
            def order():
                return [c["title"] for c in session.hjson("clients")]
            assert order().index(WINDOWS["hardware"]) < order().index(WINDOWS["cheatsheet"])
            call("hardware", "open")
            H.wait_for(lambda: focused() == WINDOWS["hardware"], "foco en Hardware", timeout=5)
            H.wait_for(lambda: order()[-1] == WINDOWS["hardware"], "Hardware encima", timeout=5)

            # Another workspace leaves it where it was; asking for it goes there.
            session.hyprctl("dispatch", f'hl.dsp.focus({{ workspace = "{home + 4}" }})')
            H.wait_for(lambda: session.hjson("activeworkspace")["id"] == home + 4, "otro escritorio")
            assert client(WINDOWS["hardware"])["workspace"]["id"] == home
            assert call("hardware", "isOpen") == "true"
            # From the launcher, which still has the keyboard, as its actions do.
            call("bottomHub", "launcher")
            H.wait_for(session.launcher_open, "el launcher")
            H.wait_for(lambda: call("windowstest", "launcherKeyboard") == "true", "el launcher tiene el teclado", timeout=5)
            session.ipc("drawers", "open", "hardware")
            H.wait_for(lambda: session.hjson("activeworkspace")["id"] == home, "de vuelta a su escritorio", timeout=5)

            # Escape, the window manager, and open again.
            H.wait_for(lambda: focused() == WINDOWS["hardware"], "foco en Hardware", timeout=5)
            H.wait_for(lambda: call("windowstest", "keyboard") == WINDOWS["hardware"], "el teclado llega a Hardware", timeout=5)
            session.tap(H.KEY_ESC)
            H.wait_for(lambda: not client(WINDOWS["hardware"]), "Escape cierra", timeout=5)
            assert client(WINDOWS["center"]), "Escape closes only its window"
            address = client(WINDOWS["center"])["address"]
            session.hyprctl("dispatch", f'hl.dsp.window.close({{ window = "address:{address}" }})')
            H.wait_for(lambda: call("center", "isOpen") == "false", "cerrada por el gestor", timeout=5)
            call("center", "open")
            H.wait_for(lambda: client(WINDOWS["center"]), "abierta otra vez", timeout=5)
            # Settings, which has its own host, comes to the front too.
            session.ipc("drawers", "open", "settings")
            H.wait_for(lambda: focused() == "Ajustes de Cortetsu", "Ajustes", timeout=8)
            fills("Ajustes de Cortetsu")
            shot("settings")
            call("center", "open")
            H.wait_for(lambda: focused() == WINDOWS["center"], "el Centro encima", timeout=5)
            session.ipc("drawers", "open", "settings")
            H.wait_for(lambda: order()[-1] == "Ajustes de Cortetsu", "Ajustes encima", timeout=5)
            session.ipc("drawers", "toggle", "settings")
            for target, title in WINDOWS.items():
                call(target, "close")
                H.wait_for(lambda: not client(title), f"{title} cerrada", timeout=5)

            # The sound popout, pinned with a click, stays when the pointer
            # leaves; another one takes its place and gives it back.
            def popout():
                return call("windowstest", "popout")
            def away():
                session.move(area["x"] + 40, area["y"] + 40)
            session.ipc("bottomHub", "control", "audio")
            H.wait_for(lambda: popout() == "audio", "el sonido", timeout=5)
            place = H.settled(lambda: json.loads(call("windowstest", "pinButton")), "el alfiler")
            session.click(*place)
            away()
            time.sleep(2)
            assert popout() == "audio", "pinned, it does not follow the pointer"
            # The same icon, hovered twice: the second time is a new request.
            battery = [float(n) for n in session.ipc("bottomHub", "batteryButton").stdout.split()]
            if battery:
                for turn in (1, 2):
                    session.move(round(battery[0] + battery[2] / 2), round(battery[1] + battery[3] / 2))
                    H.wait_for(lambda: popout() == "battery", f"la batería al pasar por ella ({turn})", timeout=5)
                    away()
                    H.wait_for(lambda: popout() == "audio", "vuelve el sonido", timeout=5)
            else:
                print("sin batería: no se prueba el paso del puntero")
            session.ipc("bottomHub", "control", "network")
            H.wait_for(lambda: popout() == "network", "la red encima", timeout=5)
            session.ipc("bottomHub", "closeControl")
            H.wait_for(lambda: popout() == "audio", "vuelve el sonido", timeout=5)
            call("center", "open")
            time.sleep(0.5)
            assert popout() == "audio", "a window does not close it"
            call("center", "close")
            place = H.settled(lambda: json.loads(call("windowstest", "pinButton")), "el alfiler")
            session.click(*place)
            away()
            H.wait_for(lambda: popout() == "", "suelto, se cierra al salir", timeout=5)

            # Claude: a panel that yields until it is pinned.
            call("claude", "open")
            time.sleep(0.5)
            assert client(CLAUDE) is None, "without the pin it is not a window"
            call("hardware", "open")
            H.wait_for(lambda: call("claude", "isOpen") == "false", "Hardware cierra el panel", timeout=5)
            call("hardware", "close")
            session.ipc("windowstest", "write", "a medias")
            assert call("claude", "pin") == "true"
            pinned = H.wait_for(lambda: (c := client(CLAUDE)) and c["pinned"] and c, "Claude anclado", timeout=5)
            H.wait_for(lambda: call("windowstest", "draft") == "", "lo escrito pasa a la ventana", timeout=5)
            fills(CLAUDE)
            shot("claude")
            right = area["x"] + area["width"] - pinned["at"][0] - pinned["size"][0]
            bottom = area["y"] + area["height"] - pinned["at"][1] - pinned["size"][1]
            assert (right, bottom) == (24, 88), (right, bottom)
            session.hyprctl("dispatch", f'hl.dsp.focus({{ workspace = "{home + 4}" }})')
            H.wait_for(lambda: client(CLAUDE)["workspace"]["id"] == home + 4, "en todos los escritorios", timeout=5)
            call("hardware", "open")
            call("bottomHub", "launcher")
            H.wait_for(session.launcher_open, "el launcher")
            assert client(CLAUDE), "nothing closes it"
            call("bottomHub", "launcher")
            # Its output is unplugged: it moves to the one that is left.
            session.hyprctl("output", "remove", output)
            H.wait_for(lambda: len(session.monitors()) == 1, "una salida menos")
            H.wait_for(lambda: client(CLAUDE), "Claude en la otra salida", timeout=8)
            call("claude", "close")
            H.wait_for(lambda: not client(CLAUDE), "Claude cerrado", timeout=5)
            assert call("claude", "isOpen") == "false"
            # In the first seconds the shell is still compiling (WarmUp): an
            # opening then must not leave the surface broken.
            for delay in (0.8, 2.4):
                session.restart_shell()
                time.sleep(delay)
                call("hardware", "open")
                H.wait_for(lambda: client(WINDOWS["hardware"]), "Hardware recién arrancado", timeout=8)
                time.sleep(1)
            log = (session.logs / "qs.log").read_text()
            bad = [l for l in log.splitlines() if any(w in l for w in ("TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a type"))]
            assert not bad, bad
        finally:
            session.stop()
    print("PASS: ventanas normales que nadie cierra, y Claude anclado en su esquina con lo que se escribía")
    return 0


if __name__ == "__main__":
    sys.exit(main())
