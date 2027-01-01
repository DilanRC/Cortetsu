#!/usr/bin/env python3
"""Nested Hyprland: surfaces turned round in the middle of their animation (7.2 F08).

The launcher, Settings, the Center, a Hub popout and the desktop editor are
opened and turned back at 25, 50 and 75 % of the real duration of their token,
then closed and reopened the same way, toggled ten times without waiting, and
once more with reduced motion. The shell samples what is drawn on every frame,
because an IPC call takes longer than a frame.

- The state at the end is the one asked for last.
- The drawn value never jumps: between two frames it moves no further than its
  easing can in that time. The launcher closes at once by design.
- Closed, nothing keeps the keyboard or the pointer: a key and a click typed
  afterwards reach the terminal underneath.
- With reduced motion the useful state is there on the next frame.
- A screen unplugged with a popout open leaves nothing open and nothing held.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
from __future__ import annotations

import argparse
import json
import os
import sys
import tempfile
import time
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/integration"))
import launcher_harness as H  # noqa: E402

SURFACES = ("launcher", "settings", "center", "popout", "desktopWidgets")
FRACTIONS = (0.25, 0.5, 0.75)

PROBE = '''
    // What is drawn of a surface: [opacity, scale].
    function motionItem(surface, screen) {
        const state = CortetsuShellState.forScreen(screen);
        if (surface === "popout")
            return CortetsuShellState.componentsFor(screen)?.popouts?.content ?? null;
        if (surface === "launcher")
            return Array.from(state?.cortetsuState?.launcherWindow?.contentItem.children ?? [])
                .find(item => item.focusSearch !== undefined) ?? null;
        return CortetsuShellState.motionItems[surface + "|" + screen.name] ?? null;
    }
    function motionValue(surface, screen) {
        // A window: the compositor maps it, nothing of the shell animates it.
        if (surface === "settings")
            return [CortetsuShellState.forScreen(screen)?.settings ? 1 : 0, 1];
        const item = motionItem(surface, screen);
        if (!item || (surface === "launcher" && !item.visible))
            return [0, 1];
        return [item.opacity, item.scale];
    }
    function motionApply(surface, screen, op) {
        const state = CortetsuShellState.forScreen(screen);
        if (surface === "popout") {
            const hub = CortetsuShellState.motionItems["hub"];
            if (op === "open")
                hub.openAttachedControlNow(screen, "audio", -1);
            else
                hub.closeAllPopouts();
        } else if (op === "open") {
            OverlayPolicy.open(CortetsuShellState.allStates(), state, surface);
        } else {
            OverlayPolicy.close(CortetsuShellState.allStates(), surface);
        }
    }
    function motionScreen(name) {
        return CortetsuScreens.screens.find(screen => screen.name === name) ?? null;
    }

    property var motionPlan: []
    property var motionSamples: []
    property var motionMarks: []
    property string motionSurface: ""
    property string motionName: ""
    property real motionStart: 0
    property real motionEnd: 0
    function motionStep() {
        const screen = motionScreen(motionName);
        const now = Date.now() - motionStart;
        if (screen) {
            const [value, scale] = motionValue(motionSurface, screen);
            motionSamples.push([now, value, scale]);
        }
        while (screen && motionPlan.length > 0 && motionPlan[0][0] <= now) {
            const op = motionPlan.shift()[1];
            motionMarks.push([motionSamples.length - 1, op]);
            motionApply(motionSurface, screen, op);
        }
        if (motionPlan.length === 0 && now >= motionEnd)
            motionFrames.running = false;
    }
    FrameAnimation { id: motionFrames; onTriggered: root.motionStep() }

    IpcHandler {
        target: "motiontest"
        function durations(): string {
            return JSON.stringify({ instant: CortetsuDesign.motionInstantMs, fast: CortetsuDesign.motionFastMs,
                standard: CortetsuDesign.motionStandardMs });
        }
        function reduced(on: bool): void { CortetsuConfig.reducedMotion = on; }
        function play(surface: string, screen: string, plan: string, tail: int): void {
            root.motionSurface = surface;
            root.motionName = screen;
            // "0:open,80:close": the IPC client splits a JSON list into arguments.
            root.motionPlan = plan.split(",").map(step => [Number(step.split(":")[0]), step.split(":")[1]]);
            root.motionEnd = root.motionPlan[root.motionPlan.length - 1][0] + tail;
            root.motionSamples = [];
            root.motionMarks = [];
            root.motionStart = Date.now();
            root.motionStep();
            motionFrames.running = true;
        }
        function trace(): string {
            return JSON.stringify({ done: !motionFrames.running, samples: root.motionSamples, marks: root.motionMarks });
        }
        // Every open flag and popout, whatever the screen.
        function open(): string {
            const out = [];
            for (const screen of CortetsuScreens.screens) {
                const state = CortetsuShellState.forScreen(screen);
                for (const name of ["launcher", "settings", "center", "desktopWidgets"])
                    if (state?.[name])
                        out.push(name);
                if (CortetsuShellState.componentsFor(screen)?.popouts?.hasCurrent)
                    out.push("popout");
            }
            return JSON.stringify(out);
        }
        // The middle of the popout on its screen, in the window that holds it.
        function popoutCentre(screen: string): string {
            const popouts = CortetsuShellState.componentsFor(root.motionScreen(screen))?.popouts;
            const at = popouts.mapToItem(null, popouts.width / 2, popouts.height / 2);
            return JSON.stringify([at.x, at.y]);
        }
    }
'''


def instrument(session: H.Session) -> None:
    """Adds the probe to this test's own copy of the shell, never to the repository."""
    base = session.shell_dir.resolve()

    def edit(relative: str, old: str, new: str) -> None:
        path = base / relative
        assert not path.is_symlink() and ROOT not in path.resolve().parents, path
        text = path.read_text()
        assert old in text, (relative, old)
        path.write_text(text.replace(old, new, 1))

    edit("shell.qml", "    ShellLifecycle {}\n", "    ShellLifecycle {}\n" + PROBE)
    for line in ("import Quickshell.Io", 'import "theme"', 'import "modules/CortetsuOverlayPolicy.js" as OverlayPolicy'):
        if line not in (base / "shell.qml").read_text().splitlines():
            edit("shell.qml", "\nShellRoot", f"\n{line}\nShellRoot")
    # The Hub's own open and close, as its IPC and its islands call them.
    edit("modules/BottomHub.qml", "    id: hubRoot\n",
         '    id: hubRoot\n    readonly property bool motionRegistered: { CortetsuShellState.motionItems["hub"] = hubRoot; return true; }\n')
    edit("modules/CortetsuShellState.qml", "    property var states: []\n",
         "    property var states: []\n    readonly property var motionItems: ({})\n")
    for relative, kind, anchor in (("modules/center/Wrapper.qml", "center", "    // An order of the user"),
                                   ("modules/desktop/EditorWrapper.qml", "desktopWidgets", "    readonly property bool shouldBeActive")):
        edit(relative, anchor, f'    Component.onCompleted: CortetsuShellState.motionItems["{kind}|" + screen.name] = root\n' + anchor)
    if 'import "../../modules"' not in (base / "modules/desktop/EditorWrapper.qml").read_text():
        edit("modules/desktop/EditorWrapper.qml", 'import "../../theme"', 'import "../../theme"\nimport ".."')
    if 'import ".."' not in (base / "modules/center/Wrapper.qml").read_text():
        edit("modules/center/Wrapper.qml", 'import "../../theme"', 'import "../../theme"\nimport ".."')


class Nest:
    def __init__(self, session: H.Session):
        self.session = session
        self.sink: Path | None = None

    def call(self, method: str, *args: str) -> str:
        result = self.session.ipc("motiontest", method, *args)
        assert result.returncode == 0, (method, args, result.stderr)
        return result.stdout.strip()

    def opened(self) -> list[str]:
        return json.loads(self.call("open"))

    def play(self, surface: str, screen: str, plan: list, tail: float = 900) -> dict:
        said = self.call("play", surface, screen, ",".join(f"{at:.0f}:{op}" for at, op in plan), str(int(tail)))
        assert not said, said
        trace = H.wait_for(lambda: (now := json.loads(self.call("trace")))["done"] and now, f"{surface}: la traza", 15)
        assert trace["marks"] and len(trace["samples"]) > 5, f"{surface}: sin muestras {trace}"
        return trace

    def client(self, screen: str) -> None:
        """A terminal under everything that reports both keys and clicks."""
        self.session.focus_monitor(screen)
        self.sink = self.session.start_client()
        # Whoever writes the sink is the terminal's reader: its stdin is the pty.
        def reader():
            for entry in Path("/proc").iterdir():
                try:
                    if entry.name.isdigit() and os.readlink(entry / "fd/1") == str(self.sink):
                        return entry / "fd/0"
                except OSError:
                    pass
        with open(H.wait_for(reader, "el lector del terminal", 5), "wb", buffering=0) as tty:
            tty.write(b"\x1b[?1000h\x1b[?1006h")
        time.sleep(0.3)

    def reaches_below(self, screen: str, offset: tuple[float, float] | None, label: str) -> None:
        """A key and then a click end up in the terminal: no layer holds either."""
        # Read now: the nested window may be resized, and the other outputs move with it.
        monitor = self.session.area(next(m for m in self.session.monitors() if m["name"] == screen))
        dx, dy = offset or (monitor["width"] / 2, monitor["height"] / 2)
        point = (round(monitor["x"] + dx), round(monitor["y"] + dy))

        def arrives(what: str, expected: bytes, act) -> None:
            before = self.sink.read_bytes()
            act()
            try:
                H.wait_for(lambda: expected in self.sink.read_bytes()[len(before):], f"{label}: {what} llega a la ventana", 4)
            except AssertionError as error:
                layers = [(name, level, layer["namespace"]) for name, data in (self.session.hjson("layers") or {}).items()
                          for level, found in data["levels"].items() for layer in found]
                active = self.session.hjson("activewindow") or {}
                raise AssertionError(f"{error}; activa {active.get('class')} «{active.get('title')}», punto {point}, "
                                     f"cursor {self.session.hyprctl('cursorpos').strip()}, recibido {self.sink.read_bytes()[len(before):]!r}, "
                                     f"clientes {[(c['class'], c['at'], c['size']) for c in self.session.hjson('clients')]}, capas {layers}") from None

        arrives("la tecla", b"a", lambda: self.session.tap(H.KEY_A))
        arrives("el clic", b"\x1b[<0;", lambda: self.session.click(*point))


def smooth(surface: str, trace: dict, duration: float, label: str) -> None:
    """No frame moves further than an ease-out can in the time it covers."""
    if surface == "settings":
        return
    closes = [index for index, op in trace["marks"] if op == "close"]
    samples = trace["samples"]
    for index in range(1, len(samples)):
        (t0, v0, s0), (t1, v1, s1) = samples[index - 1], samples[index]
        # The launcher closes at once by design, and a hidden item has no scale.
        if surface == "launcher" and v1 == 0:
            assert v0 == 0 or any(0 <= index - 1 - at <= 2 for at in closes), f"{label}: desaparece solo, {samples[index - 3:index + 1]}"
            continue
        # The steepest the curve gets is about 4.3 times linear.
        bound = 5 * max(t1 - t0, 17) / duration + 0.03
        assert abs(v1 - v0) <= bound, f"{label}: salta de {v0:.2f} a {v1:.2f} en {t1 - t0:.0f} ms ({samples[max(0, index - 4):index + 3]})"
        if v0 > 0 and v1 > 0:
            assert abs(s1 - s0) <= 0.05 * bound + 0.002, f"{label}: la escala salta de {s0:.3f} a {s1:.3f}"


def main(session: H.Session) -> None:
    instrument(session)
    preferences = session.home / ".config/cortetsu/preferences.json"
    preferences.parent.mkdir(parents=True, exist_ok=True)
    # Twice the token, the slowest the shell offers: more frames to judge.
    preferences.write_text(json.dumps({"schema": 1, "motionScale": 2}))
    # Fixed places, far from the nested window: the desktop may resize that one,
    # and outputs placed beside it would move under the pointer when the shell
    # reloads Hyprland (reduced motion does).
    with (session.home / ".config/hypr/hyprland.lua").open("a") as config:
        for index in (1, 2):
            config.write(f'hl.monitor({{ output = "HEADLESS-{index}", mode = "1280x720", position = "{8000 + 1280 * index}x0", scale = 1 }})\n')
    session.start(outputs=3)
    first, second = sorted(session.headless())[:2]
    nest = Nest(session)
    nest.client(first)
    tokens = json.loads(nest.call("durations"))
    assert min(tokens.values()) > 0, tokens
    # How long each takes to arrive and to leave, and what one frame is judged against.
    timing = {
        "launcher": (tokens["instant"], tokens["instant"], tokens["instant"]),
        "settings": (tokens["standard"], tokens["standard"], tokens["standard"]),
        "center": (tokens["fast"], tokens["fast"], tokens["fast"]),
        # A popout waits a fast token before it fades for a standard one.
        "popout": (tokens["standard"], tokens["fast"] + tokens["standard"], tokens["standard"]),
        "desktopWidgets": (tokens["fast"], tokens["fast"], tokens["fast"]),
    }
    # Where to click, from the screen's corner: None is its middle.
    points: dict[str, tuple[float, float] | None] = {surface: None for surface in SURFACES}
    print(f"tokens leídos del shell: {tokens}", flush=True)

    def closed(surface: str, label: str) -> None:
        H.wait_for(lambda: nest.opened() == [], f"{label}: nada abierto", 5)
        if surface in ("settings", "center"):
            H.wait_for(lambda: len(session.hjson("clients")) == 1, f"{label}: la ventana se fue", 5)
        nest.reaches_below(first, points[surface], label)

    def check_end(surface: str, trace: dict, want: int, label: str) -> None:
        value = trace["samples"][-1][1]
        assert abs(value - want) < 0.01, f"{label}: acaba en {value} y se pidió {want}"
        assert (surface in nest.opened()) == bool(want), f"{label}: estado {nest.opened()}"

    for surface in SURFACES:
        enter, leave, frame = timing[surface]
        # The first opening compiles the surface: not what is measured here.
        nest.play(surface, first, [[0, "open"]], 1500)
        if surface == "popout":
            at = json.loads(nest.call("popoutCentre", first))
            points[surface] = (at[0], at[1])
        nest.play(surface, first, [[0, "close"]], leave + 700)
        closed(surface, f"{surface}: calentamiento")
        midway = []
        for fraction in FRACTIONS:
            label = f"{surface}: cerrar al {int(fraction * 100)} % de abrir"
            trace = nest.play(surface, first, [[0, "open"], [fraction * enter, "close"]], leave + 500)
            smooth(surface, trace, frame, label)
            midway.append(trace["samples"][trace["marks"][-1][0]][1])
            check_end(surface, trace, 0, label)
            closed(surface, label)

            label = f"{surface}: reabrir al {int(fraction * 100)} % de cerrar"
            trace = nest.play(surface, first, [[0, "open"], [enter + 300, "close"], [enter + 300 + fraction * leave, "open"]], enter + 500)
            smooth(surface, trace, frame, label)
            midway.append(trace["samples"][trace["marks"][-1][0]][1])
            check_end(surface, trace, 1, label)
            nest.play(surface, first, [[0, "close"]], leave + 700)
            closed(surface, label)
        if surface != "settings":
            # Turned round while really half way, or the checks above prove nothing.
            assert any(0.02 < value < 0.98 for value in midway), f"{surface}: ninguna inversión a mitad {midway}"

        # Ten and eleven changes without waiting: in one frame, and one per frame.
        for gap in (0, 20):
            for count, want in ((10, 0), (11, 1)):
                label = f"{surface}: {count} cambios cada {gap} ms"
                plan = [[index * gap, "open" if index % 2 == 0 else "close"] for index in range(count)]
                trace = nest.play(surface, first, plan, enter + leave + 500)
                check_end(surface, trace, want, label)
                if want:
                    nest.play(surface, first, [[0, "close"]], leave + 700)
                closed(surface, label)
        print(f"ok  {surface}: inversiones en {[round(v, 2) for v in midway]}, ráfagas y teclado y puntero libres", flush=True)

    # Reduced motion: the useful state is there at once.
    nest.call("reduced", "true")
    assert set(json.loads(nest.call("durations")).values()) == {0}, nest.call("durations")
    for surface in SURFACES:
        trace = nest.play(surface, first, [[0, "open"], [400, "close"]], 600)
        for index, op in trace["marks"]:
            want = 1 if op == "open" else 0
            # The frame after the order, and one more for a surface built on the spot.
            after = [value for _, value, _ in trace["samples"][index + 1:index + 3]]
            assert any(abs(value - want) < 0.01 for value in after), f"{surface} sin movimiento, {op}: {after}"
        closed(surface, f"{surface} sin movimiento")
    print("ok  movimiento reducido: estado útil en el fotograma siguiente", flush=True)
    nest.call("reduced", "false")

    # The screen with the popout goes away.
    session.focus_monitor(second)
    nest.play("popout", second, [[0, "open"]], 900)
    assert nest.opened() == ["popout"], nest.opened()
    session.hyprctl("output", "remove", second)
    H.wait_for(lambda: second not in [m["name"] for m in session.monitors()], "una salida menos")
    session.focus_monitor(first)
    closed("launcher", "pantalla perdida con un popout abierto")
    session.hyprctl("output", "create", "headless", second)
    H.wait_for(lambda: second in [m["name"] for m in session.monitors()], "la salida vuelve")
    time.sleep(1.0)
    assert nest.opened() == [], nest.opened()
    print("ok  pantalla perdida: nada abierto ni capturado, y nada vuelve solo", flush=True)

    log = (session.logs / "qs.log").read_text(errors="replace")
    bad = [line for line in log.splitlines() if any(word in line for word in ("TypeError", "ReferenceError", "Binding loop", "is not a type", "Unable to assign"))]
    assert not bad, "\n".join(bad[:10])


if __name__ == "__main__":
    argparse.ArgumentParser(description=__doc__).parse_args()
    if not os.environ.get("WAYLAND_DISPLAY") or H.missing_tools():
        print(f"SKIP: falta una sesión Wayland o {', '.join(H.missing_tools())}")
        sys.exit(0)
    with tempfile.TemporaryDirectory(prefix="czm", dir="/tmp") as tmp:
        nested = H.Session(Path(tmp))
        try:
            main(nested)
        except (AssertionError, IndexError):
            print((nested.logs / "qs.log").read_text(errors="replace")[-2500:])
            raise
        finally:
            nested.stop()
    print("PASS: ninguna superficie salta, se queda a medias ni retiene teclado o puntero")
