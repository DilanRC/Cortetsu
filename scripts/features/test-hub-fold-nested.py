#!/usr/bin/env python3
"""«Más» by pointer and keyboard on every shape of screen (7.2 F07).

For a pair of scales: 540, 720 and 1080 usable pixels, the Hub along the bottom
and on a side, on each of the two screens. Nothing of the Hub leaves its edge,
what does not fit is behind «Más», and a click on its centre (worked out from
the output, not from the screen it is on) opens it there; the arrows, Enter and
Escape do the rest. A click beside it opens nothing, which is what tells a wrong
conversion of the pointer from a wrong Hub.

    test-hub-fold-nested.py --scales 1,1.5

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
import argparse
import json
import os
import re
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/integration"))
import launcher_harness as H  # noqa: E402

PROBE = '''
    IpcHandler {
        target: "hubtest"
        function hubs(): string {
            const out = {};
            for (const screen of CortetsuScreens.screens) {
                const view = CortetsuShellState.forScreen(screen)?.cortetsuState?.bottomHub?.hubView;
                if (!view) continue;
                const boxes = view.islands.filter(item => view.along(item) > 0).map(item => {
                    const at = item.mapToItem(null, 0, 0);
                    return [at.x, at.y, item.width, item.height];
                });
                const more = view.islands[5];
                const at = more.mapToItem(null, more.width / 2, more.height / 2);
                const popouts = CortetsuShellState.componentsFor(screen)?.popouts;
                out[screen.name] = { folded: view.folded, spare: view.fit.spare, length: view.length, boxes, glide: view.glide,
                    vertical: view.vertical, more: more.visible ? [at.x, at.y, more.width] : null,
                    open: popouts?.hasCurrent ? popouts.currentName : "", selected: popouts?.current?.selected ?? -1,
                    rows: (popouts?.current?.rows ?? []).map(row => row.id) };
            }
            return JSON.stringify(out);
        }
        function side(anchor: string): void { CortetsuConfig.bottomHub.anchor = anchor; }
        function text(size: real): void { for (const role of ["secondary", "body", "title", "display"]) CortetsuConfig.textScale[role] = size; }
    }
'''


def main(session: H.Session, scales: list[float]) -> None:
    shell = session.shell_dir.resolve() / "shell.qml"
    text = shell.read_text().replace("    ShellLifecycle {}\n", "    ShellLifecycle {}\n" + PROBE, 1)
    for line in ("import QtQuick", "import Quickshell.Io", 'import "modules"', 'import "services"'):
        if line not in text.splitlines():
            text = text.replace("\nShellRoot", f"\n{line}\nShellRoot", 1)
    shell.write_text(text)
    preferences = session.home / ".config/cortetsu/preferences.json"
    preferences.parent.mkdir(parents=True, exist_ok=True)
    preferences.write_text(json.dumps({"schema": 1, "favouriteApps": [f"probe{i}" for i in range(4)]}))
    session.start(outputs=3)
    names = sorted(session.headless())[:2]
    hubs = lambda: json.loads(session.ipc("hubtest", "hubs").stdout or "{}")  # noqa: E731

    def shape(length: int) -> None:
        for name, scale in zip(names, scales):
            side = round((length + 16) * scale)  # its window leaves 8 px at each end
            session.hyprctl("eval", f'hl.monitor({{ output = "{name}", mode = "{side}x{side}", position = "auto-right", scale = {scale} }})')
        try:
            H.wait_for(lambda: all(hubs().get(n, {}).get("length") == length for n in names), f"{length} px en las dos", 6)
        except AssertionError:
            print(session.ipc("hubtest", "hubs"), [(m["name"], m["width"], m["height"], m["scale"]) for m in session.monitors()])
            raise

    def point(name: str, at: list) -> tuple[int, int]:
        layer = next(layer for level in session.hjson("layers")[name]["levels"].values() for layer in level
                     if layer["namespace"] == "cortetsu-bottom-hub")
        return round(layer["x"] + at[0]), round(layer["y"] + at[1])

    done = 0
    for side in ("bottom-center", "middle-left"):
        session.ipc("hubtest", "side", side)
        H.wait_for(lambda: all(hubs()[n]["vertical"] == (side == "middle-left") for n in names), side)
        for length in (1080, 720, 540):
            shape(length)
            for name, scale in zip(names, scales):
                label = f"{side} {length} px a {scale}"
                hub = H.settled(lambda: hubs()[name], label)
                along, size = (1, 3) if hub["vertical"] else (0, 2)
                boxes = sorted(hub["boxes"], key=lambda b: b[along])
                margin = length - (boxes[-1][along] + boxes[-1][size])
                assert hub["spare"] >= 0 and boxes[0][along] >= 0 and margin >= 0, (label, hub)
                assert all(a[along] + a[size] <= b[along] + 0.5 for a, b in zip(boxes, boxes[1:])), (label, hub)
                assert bool(hub["folded"]) == bool(hub["more"]), (label, hub)
                print(f"ok  {label}: plegado {hub['folded'] or 'nada'}, sobran {hub['spare']:.0f} px", flush=True)
                if not hub["more"]:
                    continue
                session.focus_monitor(name)
                session.click(*point(name, hub["more"]))
                H.wait_for(lambda: hubs()[name]["open"] == "hubmore", f"{label}: un clic abre «Más»")
                now = H.settled(hubs, f"{label}: «Más» abierto")
                assert [n for n in names if now[n]["open"]] == [name], (label, now)
                rows = now[name]["rows"]
                assert rows and len(rows) == len(set(rows)), (label, rows)
                session.tap(H.KEY_DOWN)
                session.tap(H.KEY_DOWN)
                H.wait_for(lambda: hubs()[name]["selected"] == min(1, len(rows) - 1), f"{label}: las flechas")
                session.tap(H.KEY_ESC)
                H.wait_for(lambda: not hubs()[name]["open"], f"{label}: Escape cierra")
                if space := next((at for at, row in enumerate(rows) if row.startswith("space:")), None):
                    # From the keyboard: the focus stayed on «Más».
                    session.tap(H.KEY_RETURN)
                    H.wait_for(lambda: hubs()[name]["open"] == "hubmore", f"{label}: Intro abre desde «Más»")
                    H.wait_for(lambda: hubs()[name]["selected"] == 0, f"{label}: y elige la primera")
                    for _ in range(space):
                        session.tap(H.KEY_DOWN)
                    session.tap(H.KEY_RETURN)
                    wanted = int(rows[space].split(":")[1])
                    H.wait_for(lambda: session.hjson("activeworkspace")["id"] == wanted, f"{label}: va al escritorio {wanted}")
                    H.wait_for(lambda: not hubs()[name]["open"], f"{label}: y cierra")
                done += 1
    # 540 on both edges and 720 along the bottom, on each screen.
    assert done == 6, f"«Más» apareció en {done} formas"

    # A point beside it, as far off as the scale would put it: nothing opens.
    name = names[1]
    at = hubs()[name]["more"]
    session.click(*point(name, [at[0] + 90, at[1] - at[2] * 1.5]))
    time.sleep(0.5)
    assert not hubs()[name]["open"], "un clic fuera del botón no abre nada"

    # The screen grows with the list open: it closes, and it can be opened again.
    session.click(*point(name, at))
    H.wait_for(lambda: hubs()[name]["open"] == "hubmore", "abierto antes del cambio")
    shape(1600)
    H.wait_for(lambda: not hubs()[name]["folded"] and not hubs()[name]["open"], "con sitio se cierra sola")
    session.ipc("hubtest", "text", "1.25")
    shape(540)
    hub = H.settled(lambda: hubs()[name], "texto ampliado")
    assert hub["spare"] >= 0 and hub["more"], hub
    # It was left right there, and a pointer that does not move tells nothing.
    x, y = point(name, hub["more"])
    session.move(x + 200, y + 100)
    session.click(*point(name, hub["more"]))
    H.wait_for(lambda: hubs()[name]["open"] == "hubmore", "con texto ampliado también se abre")
    log = re.sub(r"\x1b\[[0-9;]*m", "", (session.logs / "qs.log").read_text(errors="replace"))
    bad = [line for line in log.splitlines() if any(word in line for word in ("TypeError", "ReferenceError", "Binding loop", "is not a type"))]
    assert not bad, "\n".join(bad[:10])
    print(f"PASS: «Más» se abre, se recorre y se cierra en {done} formas con escalas {scales}", flush=True)


if __name__ == "__main__":
    parser = argparse.ArgumentParser()
    parser.add_argument("--scales", default="1,1.5")
    wanted = [float(value) for value in parser.parse_args().scales.split(",")]
    if not os.environ.get("WAYLAND_DISPLAY") or H.missing_tools():
        print(f"SKIP: falta una sesión Wayland o {', '.join(H.missing_tools())}")
        sys.exit(0)
    with tempfile.TemporaryDirectory(prefix="czf", dir="/tmp") as tmp:
        nested = H.Session(Path(tmp))
        try:
            main(nested, wanted)
        except AssertionError:
            print((nested.logs / "qs.log").read_text(errors="replace")[-1500:])
            raise
        finally:
            nested.stop()
