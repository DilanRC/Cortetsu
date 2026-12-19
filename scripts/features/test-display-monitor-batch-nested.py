#!/usr/bin/env python3
"""Nested Hyprland: monitor rules sent one per eval overlap; one batch does not.

The display transaction (display.rs eval_batches) sends every hl.monitor of a
plan in a single `hyprctl eval`. Hyprland arranges the layout after each eval and
leaves a lasting «monitor overlaps» notice (log: checkOverlapsAndNotify) when a
state in between overlaps. Two headless outputs side by side, HDMI-like 1920 wide
at x=0 and eDP-like at x=1920, then HDMI to scale 1.5 and eDP to x=1280:
- eDP first, one eval each: overlap. (Control: proves the detector sees it.)
- both in one eval, eDP first, in both directions: no overlap.

Run it through scripts/integration/ws2_run.py (nested-regressions.py does).
"""
from __future__ import annotations

import json
import os
from pathlib import Path
import shutil
import subprocess
import sys
import tempfile
import time

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / "integration"))
from nested_gpu import compositor_env  # noqa: E402


def rule(name: str, x: int, scale: float) -> str:
    return f'hl.monitor({{ output = "{name}", mode = "1920x1080", position = "{x}x0", scale = {scale} }})'


def main() -> int:
    base = Path(tempfile.mkdtemp(prefix="cdb", dir="/tmp"))
    runtime = Path(tempfile.mkdtemp(prefix="czr", dir="/tmp"))
    compositor = None
    try:
        config = base / "home/.config/hypr"
        config.mkdir(parents=True)
        (config / "hyprland.lua").write_text(
            "hl.config({ debug = { disable_logs = false } })\n"
            'hl.monitor({ output = "WAYLAND-1", mode = "preferred", position = "0x4000", scale = 1 })\n')
        parent = os.environ["WAYLAND_DISPLAY"]
        parent = parent if parent.startswith("/") else str(Path(os.environ["XDG_RUNTIME_DIR"]) / parent)
        env = {"HOME": str(base / "home"), "PATH": os.environ["PATH"], "XDG_RUNTIME_DIR": str(runtime),
               "WAYLAND_DISPLAY": parent}
        compositor = subprocess.Popen(["Hyprland"], cwd=base, env=compositor_env(env, base), start_new_session=True,
                                      stdout=subprocess.DEVNULL, stderr=subprocess.STDOUT)
        deadline = time.monotonic() + 20
        while time.monotonic() < deadline and not any((runtime / "hypr").glob("*/.socket.sock")):
            time.sleep(0.1)
        signature = next((runtime / "hypr").iterdir()).name
        henv = {**os.environ, "XDG_RUNTIME_DIR": str(runtime), "HYPRLAND_INSTANCE_SIGNATURE": signature}

        def hyprctl(*args: str) -> str:
            return subprocess.run(["/usr/bin/hyprctl", *args], env=henv, text=True, capture_output=True, check=True).stdout

        time.sleep(1.5)
        hyprctl("output", "create", "headless")
        hyprctl("output", "create", "headless")
        time.sleep(1)
        hdmi, edp = "HEADLESS-1", "HEADLESS-2"
        log = runtime / "hypr" / signature / "hyprland.log"

        def overlaps() -> int:
            return log.read_text(errors="replace").count("detected overlap")

        def reset() -> None:
            hyprctl("eval", rule(hdmi, 0, 1) + "\n" + rule(edp, 1920, 1))
            time.sleep(0.5)

        def positions() -> dict:
            return {m["name"]: (m["x"], m["scale"]) for m in json.loads(hyprctl("monitors", "-j"))}

        reset()
        assert overlaps() == 0, "the start layout overlaps"
        before = overlaps()
        hyprctl("eval", rule(edp, 1280, 1))
        time.sleep(0.4)
        hyprctl("eval", rule(hdmi, 0, 1.5))
        time.sleep(0.4)
        assert overlaps() > before, "control: eDP first, one eval each, should overlap"
        reset()
        before = overlaps()
        hyprctl("eval", rule(edp, 1280, 1) + "\n" + rule(hdmi, 0, 1.5))
        time.sleep(0.6)
        assert positions()[edp] == (1280, 1) and positions()[hdmi] == (0, 1.5), positions()
        hyprctl("eval", rule(edp, 1920, 1) + "\n" + rule(hdmi, 0, 1))
        time.sleep(0.6)
        assert positions()[edp] == (1920, 1) and positions()[hdmi] == (0, 1), positions()
        assert overlaps() == before, "a single eval with every monitor rule must not overlap"
        print("PASS: one eval per monitor overlaps, one batch does not")
        return 0
    finally:
        if compositor:
            try:
                os.killpg(compositor.pid, 15)
                compositor.wait(10)
            except Exception:
                pass
        shutil.rmtree(base, ignore_errors=True)
        shutil.rmtree(runtime, ignore_errors=True)


if __name__ == "__main__":
    sys.exit(main())
