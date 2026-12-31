#!/usr/bin/env python3
"""The launcher's window stays ready while closed, and leaves a fullscreen window alone.

    python3 scripts/integration/ws2_run.py --workspace N LOG -- \\
        python3 scripts/features/test-launcher-window-nested.py [--runs 12] [--max-frame-ms 16]

The real shell runs in a nested Hyprland (launcher_harness), with a probe at the
root of the test's own copy that stamps the frames of the launcher's window:

- closed, the same layer stays mapped on each output, draws nothing and lets
  clicks and keys through;
- closed with its right-click menu open (Escape once, or Super), nothing of the
  menu stays on screen or comes back;
- open, it is above an Overlay surface mapped before it (a password dialog);
- trigger -> first frame, and -> 99 % opacity, over --runs openings;
- with a window fullscreen, the layer leaves that output only, Hyprland makes
  the window the output's solitary client, and the launcher still opens over it;
- after fullscreen the layer is back.
"""
from __future__ import annotations

import argparse
import json
import os
import re
import statistics
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

PROBE = """
import QtQuick
import QtQuick.Controls
import Quickshell
import Quickshell.Io
import Quickshell.Wayland
import "modules"

Scope {
    id: root
    property var state: null
    property bool armed: false
    property real start: 0
    readonly property var host: state?.cortetsuState?.launcherWindow ?? null
    readonly property var win: host?.contentItem?.Window.window ?? null

    function find(item: var, name: string): var {
        if (item?.objectName === name)
            return item;
        for (const child of item?.children ?? []) {
            const found = root.find(child, name);
            if (found)
                return found;
        }
        return null;
    }
    Connections {
        target: root.armed ? root.win : null
        function onFrameSwapped(): void {
            const opacity = root.find(root.host.contentItem, "launcherSearch")?.parent?.opacity ?? -1;
            console.log("BENCH frame " + opacity.toFixed(3) + " t=" + (Date.now() - root.start));
        }
    }
    // Stands for a dialog: Overlay, whole output, exclusive keyboard.
    PanelWindow {
        id: dialog
        visible: false
        color: "transparent"
        exclusionMode: ExclusionMode.Ignore
        WlrLayershell.namespace: "probe-dialog"
        WlrLayershell.layer: WlrLayer.Overlay
        WlrLayershell.keyboardFocus: WlrKeyboardFocus.Exclusive
        anchors { top: true; bottom: true; left: true; right: true }
    }
    IpcHandler {
        target: "bench"
        function showDialog(screen: string, on: bool): string {
            dialog.screen = Quickshell.screens.find(item => item.name === screen);
            dialog.visible = on;
            return "ok";
        }
        // Whether a menu or dialog of the launcher is on screen.
        function popups(): string {
            return "popups:" + (root.host.contentItem.Overlay.overlay?.visible ?? false);
        }
        function searchPoint(): string {
            const field = root.find(root.host.contentItem, "launcherSearch");
            const point = field.mapToItem(null, field.width / 2, field.height / 2);
            return "at:" + JSON.stringify([Math.round(point.x), Math.round(point.y)]);
        }
        function query(): string {
            return "query:" + (root.find(root.host.contentItem, "launcherSearch")?.text ?? "");
        }
        function watch(screen: string): string {
            root.state = CortetsuShellState.forScreen(Quickshell.screens.find(item => item.name === screen));
            root.start = Date.now();
            root.armed = true;
            return "ok";
        }
        function open(screen: string): string {
            watch(screen);
            root.state.launcher = true;
            return "ok";
        }
        function close(): string {
            root.state.launcher = false;
            return "ok";
        }
    }
}
"""
FRAME = re.compile(r"BENCH frame (-?[\d.]+) t=(\d+)")


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__, formatter_class=argparse.RawDescriptionHelpFormatter)
    parser.add_argument("--runs", type=int, default=12)
    # Measured 2026-12-30 at 144 Hz: 8 ms with the window kept, 24 ms when it was built on every open.
    parser.add_argument("--max-frame-ms", type=float, default=16)
    args = parser.parse_args()
    if not os.environ.get("WAYLAND_DISPLAY"):
        print("SKIP: requiere una sesión Wayland para anidar Hyprland")
        return 0
    if missing := H.missing_tools() + ([] if H.shutil.which("kitty") else ["kitty"]):
        print(f"SKIP: faltan {', '.join(missing)}")
        return 0
    failures: list[str] = []

    def check(ok: bool, message: str) -> None:
        print(("ok   " if ok else "FAIL ") + message, flush=True)
        if not ok:
            failures.append(message)

    with tempfile.TemporaryDirectory(prefix="czw", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        try:
            shell = session.shell_dir.resolve()
            (shell / "LauncherProbe.qml").write_text(PROBE, encoding="utf-8")
            text = (shell / "shell.qml").read_text(encoding="utf-8")
            assert "Lock { id: lock }" in text, "shell.qml cambió: el sondeo necesita un ancla"
            (shell / "shell.qml").write_text(text.replace("Lock { id: lock }", "Lock { id: lock }\n    LauncherProbe {}"), encoding="utf-8")
            session.start(outputs=3)
            log = session.logs / "qs.log"
            home, other = session.headless()[:2]
            session.hyprctl("eval", f'hl.monitor({{ output = "{home}", mode = "1920x1080@144", position = "auto-right", scale = 1 }})')
            session.focus_monitor(home)
            sink = session.start_client()
            time.sleep(1.5)

            def layers() -> dict[str, str]:
                return {layer["monitor"]: layer["address"] for layer in session.launcher_layers()}

            def bench(method: str, *params: str, wait: float = 0.6) -> list[tuple[float, int]]:
                offset = log.stat().st_size
                out = session.ipc("bench", method, *params)
                assert out.stdout.strip() == "ok", f"{method}: {out.stdout!r} {out.stderr!r}"
                time.sleep(wait)
                return [(float(o), int(t)) for o, t in FRAME.findall(log.read_bytes()[offset:].decode(errors="replace"))]

            def monitor(name: str) -> dict:
                return next(m for m in session.monitors() if m["name"] == name)

            def reaches_client(label: str) -> None:
                before = sink.read_text()
                session.focus_monitor(home)
                session.click(monitor(home)["x"] + 960, monitor(home)["y"] + 540)
                session.tap(H.KEY_A)
                time.sleep(0.4)
                check(len(sink.read_text()) > len(before), f"{label}: el clic y la tecla llegan a la ventana")

            ready = layers()
            check({home, other} <= ready.keys(), f"cerrado, la capa está lista en cada salida ({sorted(ready)})")
            reaches_client("cerrado")
            idle = bench("watch", home, wait=2)
            check(len(idle) <= 2, f"cerrado, la ventana no dibuja ({len(idle)} fotogramas en 2 s)")

            first, whole = [], []
            for run in range(args.runs + 1):  # the first opening warms caches and is not counted
                frames = bench("open", home)
                assert frames, "ningún fotograma al abrir"
                if frames[0][0] >= 0.99:
                    check(False, f"apertura {run}: un fotograma opaco antes del fundido {frames[:3]}")
                done = next((t for o, t in frames if o >= 0.99), None)
                if done is None:
                    check(False, f"apertura {run}: no llega a opaco")
                if run:
                    first.append(frames[0][1])
                    whole.append(done or 0)
                bench("close", wait=0.3)
            check(statistics.median(first) <= args.max_frame_ms,
                  f"primer fotograma {statistics.median(first)} ms ({min(first)}-{max(first)}), completo {statistics.median(whole)} ms ({min(whole)}-{max(whole)})")
            check(layers() == ready, "tras abrir y cerrar es la misma capa")
            reaches_client("tras cerrar")

            def popups() -> str:
                return session.ipc("bench", "popups").stdout.strip()

            def open_menu() -> None:
                session.focus_monitor(home)
                bench("open", home)
                session.tap(H.KEY_E)
                time.sleep(0.4)
                session.move(monitor(home)["x"] + 960, monitor(home)["y"] + 560)
                session.send(f"button {H.BTN_LEFT + 1} 1")
                session.send(f"button {H.BTN_LEFT + 1} 0")
                time.sleep(0.5)
                check(popups() == "popups:true", "el clic derecho abre el menú")

            open_menu()
            field = json.loads(session.ipc("bench", "searchPoint").stdout.strip().removeprefix("at:"))
            session.click(monitor(home)["x"] + field[0], monitor(home)["y"] + field[1])
            time.sleep(0.5)
            check(popups() == "popups:false" and session.launcher_states()[home],
                  "un clic en otra parte del launcher cierra solo el menú")
            bench("close")

            for label, key in (("Escape", H.KEY_ESC), ("Super", H.KEY_LEFTMETA)):
                open_menu()
                session.tap(key)
                time.sleep(0.5)
                check(not session.launcher_states()[home], f"{label} con el menú abierto cierra el launcher de una vez")
                bench("close")
                check(popups() == "popups:false", f"{label}: no queda menú a la vista")
                bench("open", home)
                check(popups() == "popups:false", f"{label}: el menú no vuelve al abrir")
                bench("close")
                reaches_client(f"{label} con menú")

            bench("showDialog", home, "true")
            bench("open", home)
            overlay = [layer["namespace"] for layer in session.hjson("layers")[home]["levels"]["3"]]
            check(overlay[-1:] == ["cortetsu-launcher"] and "probe-dialog" in overlay,
                  f"abierto queda sobre un diálogo anterior ({overlay})")
            session.tap(H.KEY_A)
            time.sleep(0.3)
            typed = session.ipc("bench", "query").stdout.strip()
            check(typed == "query:a", f"y la tecla va a su búsqueda ({typed})")
            bench("close")
            bench("showDialog", home, "false")
            reaches_client("cerrado el diálogo")

            session.hyprctl("dispatch", 'hl.dsp.window.fullscreen({ mode = "fullscreen" })')
            time.sleep(1.5)
            check((session.hjson("activewindow") or {}).get("fullscreen") == 2, "la ventana está a pantalla completa")
            check(home not in layers() and other in layers(), f"la capa deja solo la salida a pantalla completa ({sorted(layers())})")
            state = monitor(home)
            check(str(state.get("solitary", "0")) not in ("0", "", "0x0"),
                  f"la ventana es el cliente único ({state.get('solitary')}, {state.get('solitaryBlockedBy')})")
            check(bool(bench("open", home)) and home in layers(), "a pantalla completa el launcher aún se abre")
            bench("close")
            time.sleep(0.5)
            check(home not in layers(), "y al cerrarlo la capa se va otra vez")
            reaches_client("a pantalla completa")
            session.hyprctl("dispatch", 'hl.dsp.window.fullscreen({ mode = "fullscreen" })')
            time.sleep(1.5)
            check(home in layers(), "al salir de pantalla completa la capa vuelve")
            bad = [line for line in log.read_text(errors="replace").splitlines()
                   if any(word in line for word in ("TypeError", "ReferenceError", "Binding loop", "Unable to assign"))]
            check(not bad, f"registro sin errores de QML {json.dumps(bad[:3])}")
            pss = next(int(line.split()[1]) for line in Path(f"/proc/{session.shell.pid}/smaps_rollup").read_text().splitlines()
                       if line.startswith("Pss:")) // 1024
            print(f"PSS del shell: {pss} MiB")
        finally:
            session.stop()
    if failures:
        print(f"FAIL: {len(failures)} comprobaciones de la ventana del launcher")
        return 1
    print("PASS: la ventana del launcher queda lista al cerrar y deja libre la pantalla completa")
    return 0


if __name__ == "__main__":
    sys.exit(main())
