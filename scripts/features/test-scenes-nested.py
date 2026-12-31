#!/usr/bin/env python3
"""Nested Hyprland: a scene through a monitor that leaves and comes back, and
surfaces opened and closed faster than they animate.

The scene is tried on the real desktop with two outputs. Unplugging one makes
the trial again, without its part; confirmed that way, the part is kept, and
when the output returns it is offered and placed once. Ten toggles in the
middle of an opening leave the state the last one asked for and no layer that
still takes the keyboard or the pointer.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
from __future__ import annotations

import json
import sys
import tempfile
import time
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
import launcher_harness as H  # noqa: E402

PROBE = '''
    IpcHandler {
        target: "scenestest"
        function save(): string { return DesktopScenes.save("Trabajo"); }
        function add(type: string, screen: string): string { return DesktopWidgets.add(type, screen); }
        function move(id: string, cx: real, cy: real): void { DesktopWidgets.update(id, { cx, cy }); }
        function look(): string {
            return JSON.stringify({ items: DesktopWidgets.items, saved: CortetsuConfig.desktopWidgets, trial: DesktopScenes.previewing,
                missing: (DesktopScenes.plan?.missing ?? []).concat(DesktopScenes.plan?.ask ?? []), offer: DesktopScenes.offer?.roles ?? [], outputs: DesktopScenes.outputs.map(o => o.name) });
        }
        // What the launcher offers to resolve, by its own search.
        function pending(): string { return JSON.stringify(Actions.palette("ver operacion").map(row => row.name)); }
        // Every surface flag, and every retained window that would take input.
        function open(): string {
            const names = ["launcher", "session", "dashboard", "settings", "sidebar", "overview", "calendar", "clipboard", "claude", "desktopWidgets"];
            const out = [];
            for (const state of CortetsuShellState.allStates()) {
                for (const name of names)
                    if (state[name]) out.push(name);
                const window = state.cortetsuState?.retainedSurfacesWindow;
                if (window?.visible || window?.surfaceOpen) out.push("retained-window");
            }
            return JSON.stringify(out);
        }
        function toggle(name: string, times: int): void {
            for (let i = 0; i < times; i++)
                OverlayPolicy.toggle(CortetsuShellState.allStates(), CortetsuShellState.forActive(), name);
        }
    }
'''


def main() -> int:
    with tempfile.TemporaryDirectory(prefix="czc", dir="/tmp") as tmp:
        session = H.Session(Path(tmp))
        shell = session.shell_dir.resolve()
        text = (shell / "shell.qml").read_text()
        text = text.replace("    ShellLifecycle {}\n", "    ShellLifecycle {}\n" + PROBE, 1)
        assert PROBE in text
        for line in ("import QtQuick", "import Quickshell.Io", 'import "modules"', 'import "services"', 'import "modules/CortetsuOverlayPolicy.js" as OverlayPolicy', 'import "modules/launcher/services"'):
            if line not in text:
                text = line + "\n" + text
        (shell / "shell.qml").write_text(text)

        def call(target, method, *args):
            result = session.ipc(target, method, *args)
            assert result.returncode == 0, (target, method, result.stderr)
            return result.stdout.strip()

        def look():
            return json.loads(call("scenestest", "look"))

        try:
            session.start(outputs=3)
            first, second = session.headless()[:2]
            session.focus_monitor(first)

            clock = call("scenestest", "add", "clock", first)
            memory = call("scenestest", "add", "memory", second)
            call("scenestest", "move", clock, "0.2", "0.2")
            H.settled(look, "los widgets")
            scene = call("scenestest", "save")
            assert scene.startswith("scene-"), scene
            call("scenestest", "move", clock, "0.8", "0.8")
            call("scenestest", "move", memory, "0.5", "0.5")
            before = look()["saved"]

            # On trial: shown, not saved. Closing the way Escape does gives it back.
            assert call("scenes", "preview", scene) == "true"
            state = look()
            assert state["trial"] and state["saved"] == before and state["items"] != before, state
            assert "Ver operación pendiente" in json.loads(call("scenestest", "pending")), call("scenestest", "pending")
            call("scenes", "cancel")
            assert look()["items"] == before
            assert "Ver operación pendiente" not in json.loads(call("scenestest", "pending"))

            # An output leaves in the middle of a trial.
            call("scenes", "preview", scene)
            assert look()["missing"] == [], look()
            session.hyprctl("output", "remove", second)
            H.wait_for(lambda: second not in look()["outputs"], "una salida menos")
            state = H.wait_for(lambda: (now := look())["trial"] and len(now["missing"]) == 1 and now, "el plan se rehace", timeout=5)
            assert state["saved"] == before, "a trial was saved by unplugging"
            assert [i for i in state["items"] if i["id"] == memory] == [i for i in before if i["id"] == memory], state

            # Kept without that output, its part waits; back, it is offered.
            assert call("scenes", "confirm") == "true"
            state = H.wait_for(lambda: not (now := look())["trial"] and now, "la escena en el disco")
            assert not state["trial"] and state["offer"] == [] and state["saved"] == state["items"], state
            session.hyprctl("output", "create", "headless", second)
            state = H.wait_for(lambda: second in (now := look())["outputs"] and now["offer"] and now, "la escena se ofrece otra vez", timeout=8)
            assert next(i for i in state["items"] if i["id"] == memory) == next(i for i in before if i["id"] == memory), "nothing moves by itself"
            call("scenes", "preview", scene)
            assert look()["missing"] == [], look()
            assert call("scenes", "confirm") == "true"
            state = H.wait_for(lambda: not (now := look())["trial"] and now, "la escena en el disco")
            assert state["offer"] == [] and len([i for i in state["items"] if i["id"] == memory]) == 1 and len(state["items"]) == 2, state
            assert next(i for i in state["items"] if i["id"] == memory)["screen"] == second, state

            # Ten toggles, faster than any animation, then closed.
            for name in ("launcher", "clipboard", "calendar", "dashboard", "sidebar", "overview", "claude"):
                call("scenestest", "toggle", name, "11")
                assert name in json.loads(call("scenestest", "open")), f"{name}: eleven toggles leave it open"
                for _ in range(9):
                    call("scenestest", "toggle", name, "1")
                H.wait_for(lambda: json.loads(call("scenestest", "open")) == [], f"{name} cerrado del todo", timeout=5)
            H.wait_for(lambda: not session.launcher_open(), "sin launcher")

            log = (session.logs / "qs.log").read_text()
            bad = [l for l in log.splitlines() if any(w in l for w in ("TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a type"))]
            assert not bad, bad
        finally:
            session.stop()
    print("PASS: una escena a prueba sobrevive a un monitor que se va, y diez cambios seguidos no dejan nada abierto")
    return 0


if __name__ == "__main__":
    sys.exit(main())
