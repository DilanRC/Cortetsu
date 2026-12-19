#!/usr/bin/env python3
"""Nested Hyprland: lid closed with an external monitor turns the internal panel off.

`cortetsu-display-transaction lid` (display.rs `lid`) compares logind's LidClosed,
the policy and the outputs. Here logind is a fake busctl and the compositor is a
nested Hyprland with two headless outputs, the first named eDP-1 so the internal
panel is detected by its name. Nothing touches the desktop's compositor or logind.

Controls: with the lid closed and no sync the internal panel is still active and
holds the focus (the 2026-12-19 finding); a plain monitor rule does not wake a
disabled output (why the rule carries disabled = false).

Also: the probe shows the panel the lid turned off as it was (a display change must never persist it as disabled); the rule is read again
each time; waking ignores an active preview or a corrupt journal; headless outputs are not monitors.

Cases: lid open and no external touch nothing; lid closed with an external turns
eDP-1 off and the focus and its workspace go to the external; running again is a
no-op; lid open restores mode, position and scale and the workspace returns; the
external leaving, the policy turned off, or an unreadable logind never leave the
machine without an active output.

CORTETSU_HARDWARE_RUNTIME names the binary under test (default: the repo's build).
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

ROOT = Path(__file__).resolve().parents[2]
sys.path.insert(0, str(ROOT / "scripts/integration"))
from nested_gpu import compositor_env  # noqa: E402

FAKE_BUSCTL = """#!/bin/sh
# Fake busctl: the lid file says what logind answers.
case "$(cat "$LID_FILE")" in
  closed) echo '{"type":"b","data":true}' ;;
  open) echo '{"type":"b","data":false}' ;;
  garbled) echo 'not json' ;;
  fail) echo 'Failed to get property' >&2; exit 1 ;;
  hang) sleep 30 ;;
esac
"""


def runtime_binary() -> Path:
    if os.environ.get("CORTETSU_HARDWARE_RUNTIME"):
        # Named on purpose: never fall back to another binary.
        return Path(os.environ["CORTETSU_HARDWARE_RUNTIME"])
    candidates = [
                  ROOT / "dist/native/cortetsu-hardware-runtime",
                  ROOT / "cortetsu/hardware-runtime-rs/target/release/cortetsu-hardware-runtime",
                  ROOT / "cortetsu/hardware-runtime-rs/target/debug/cortetsu-hardware-runtime"]
    for candidate in candidates:
        if candidate and Path(candidate).is_file():
            return Path(candidate)
    raise SystemExit("ERROR: build the hardware runtime (scripts/build-native.sh) first")


def main() -> int:
    binary = runtime_binary()
    base = Path(tempfile.mkdtemp(prefix="cdl", dir="/tmp"))
    runtime = Path(tempfile.mkdtemp(prefix="czl", dir="/tmp"))
    compositor = None
    try:
        config = base / "home/.config/hypr"
        config.mkdir(parents=True)
        (config / "hyprland.lua").write_text(
            'hl.monitor({ output = "WAYLAND-1", mode = "preferred", position = "0x4000", scale = 1 })\n')
        fakes = base / "fakes"
        fakes.mkdir()
        (fakes / "busctl").write_text(FAKE_BUSCTL)
        (fakes / "busctl").chmod(0o755)
        lid_file = base / "lid"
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
        henv = {**os.environ, "XDG_RUNTIME_DIR": str(runtime), "HYPRLAND_INSTANCE_SIGNATURE": signature,
                "HOME": str(base / "home"), "PATH": f"{fakes}:{os.environ['PATH']}",
                "LID_FILE": str(lid_file), "CORTETSU_HYPRCTL": "/usr/bin/hyprctl"}

        def hyprctl(*args: str) -> str:
            return subprocess.run(["/usr/bin/hyprctl", *args], env=henv, text=True, capture_output=True, check=True).stdout

        def monitors() -> dict:
            return {m["name"]: m for m in json.loads(hyprctl("monitors", "all", "-j"))}

        def lid(state: str, *extra: str) -> dict:
            lid_file.write_text(state)
            result = subprocess.run([str(binary), "cortetsu-display-transaction", "lid", *extra], env=henv,
                                    text=True, capture_output=True)
            assert result.stdout.strip(), f"lid printed nothing: {result.stderr}"
            return {**json.loads(result.stdout), "_code": result.returncode}

        def focused() -> str:
            return json.loads(hyprctl("activeworkspace", "-j"))["monitor"]

        def settle(seconds: float = 0.6) -> None:
            time.sleep(seconds)

        def workspace_monitor(name: str) -> str:
            return next(w["monitor"] for w in json.loads(hyprctl("workspaces", "-j")) if w["name"] == name)

        time.sleep(1.5)
        hyprctl("output", "create", "headless", "eDP-1")
        hyprctl("output", "create", "headless", "HDMI-A-1")
        settle(1)
        hyprctl("eval",
                'hl.monitor({ output = "eDP-1", mode = "1920x1080", position = "0x0", scale = 1.25 })\n'
                'hl.monitor({ output = "HDMI-A-1", mode = "1920x1080", position = "1536x0", scale = 1 })\n'
                'hl.monitor({ output = "WAYLAND-1", disabled = true })\n'
                'hl.workspace_rule({ workspace = "1", monitor = "eDP-1", persistent = true, default = true })\n'
                'hl.workspace_rule({ workspace = "11", monitor = "HDMI-A-1", persistent = true, default = true })')
        settle()
        hyprctl("dispatch", 'hl.dsp.focus({ workspace = "1" })')
        settle(0.3)
        assert focused() == "eDP-1" and workspace_monitor("1") == "eDP-1", (focused(), workspace_monitor("1"))
        edp = monitors()["eDP-1"]
        start = (edp["x"], edp["y"], edp["scale"], edp["width"], edp["height"])

        # Control: nothing has run, the lid is closed, and the panel under it keeps the focus.
        lid_file.write_text("closed")
        assert not monitors()["eDP-1"]["disabled"] and focused() == "eDP-1", "control: closed lid alone moves nothing"

        bad = lid("closed", "--policy", "maybe")
        assert not bad["ok"] and bad["_code"] != 0 and not monitors()["eDP-1"]["disabled"], bad

        # Lid open, or logind unreadable: nothing is touched.
        for answer in ("open", "garbled", "fail"):
            result = lid(answer)
            assert result["ok"] and result["action"] == "none", (answer, result)
            assert not monitors()["eDP-1"]["disabled"], answer
        started = time.monotonic()
        result = lid("hang")
        assert result["ok"] and result["action"] == "none" and time.monotonic() - started < 10, result
        assert not monitors()["eDP-1"]["disabled"], "unanswered logind"

        # Lid closed, no external output: logind suspends, Cortetsu does nothing.
        hyprctl("eval", 'hl.monitor({ output = "HDMI-A-1", disabled = true })')
        settle()
        result = lid("closed")
        assert result["ok"] and result["action"] == "none" and result["reason"] == "no external output", result
        assert not monitors()["eDP-1"]["disabled"], "no external: the panel stays on"
        # A headless output (a remote desktop, a virtual display) is not a monitor anyone looks at.
        hyprctl("output", "create", "headless", "HEADLESS-9")
        settle()
        result = lid("closed")
        assert result["ok"] and result["action"] == "none" and not monitors()["eDP-1"]["disabled"], result
        hyprctl("output", "remove", "HEADLESS-9")
        settle()
        assert not (runtime / "cortetsu-display-lid.json").exists()
        hyprctl("eval", 'hl.monitor({ output = "HDMI-A-1", mode = "1920x1080", position = "1536x0", scale = 1, disabled = false })')
        settle()

        # Lid closed with the external on: the panel goes off, focus and workspace follow.
        result = lid("closed")
        assert result["ok"] and result["action"] == "disabled" and result["output"] == "eDP-1", result
        settle()
        assert monitors()["eDP-1"]["disabled"] and not monitors()["HDMI-A-1"]["disabled"], monitors().keys()
        assert focused() == "HDMI-A-1", f"focus must leave the closed lid, is on {focused()}"
        assert workspace_monitor("1") == "HDMI-A-1", workspace_monitor("1")
        assert (runtime / "cortetsu-display-lid.json").exists()
        again = lid("closed")
        assert again["ok"] and monitors()["eDP-1"]["disabled"], again

        # Control: a plain monitor rule does not wake a disabled output.
        hyprctl("eval", 'hl.monitor({ output = "eDP-1", mode = "1920x1080", position = "0x0", scale = 1.25 })')
        settle()
        assert monitors()["eDP-1"]["disabled"], "control: without disabled = false the output stays off"

        # Lid open: the panel returns as it was and its workspace comes back.
        result = lid("open")
        assert result["ok"] and result["action"] == "enabled", result
        settle()
        edp = monitors()["eDP-1"]
        assert not edp["disabled"], "the panel must be back"
        assert (edp["x"], edp["y"], edp["scale"], edp["width"], edp["height"]) == start, (edp, start)
        assert workspace_monitor("1") == "eDP-1", workspace_monitor("1")
        assert not (runtime / "cortetsu-display-lid.json").exists()

        # Close again, then the external leaves: the panel comes back instead of leaving no output.
        assert lid("closed")["action"] == "disabled"
        settle()
        hyprctl("output", "remove", "HDMI-A-1")
        settle()
        assert monitors()["FALLBACK"]["disabled"] is False, "control: Hyprland's virtual output is the only one active"
        result = lid("closed")
        assert result["ok"] and result["action"] == "enabled", result
        settle()
        assert not monitors()["eDP-1"]["disabled"], "no external left: the panel must be on"
        hyprctl("output", "create", "headless", "HDMI-A-1")
        settle(1)
        hyprctl("eval", 'hl.monitor({ output = "HDMI-A-1", mode = "1920x1080", position = "1536x0", scale = 1 })')
        settle()

        # Close again, then the setting is turned off: the panel returns.
        assert lid("closed")["action"] == "disabled"
        settle()
        result = lid("closed", "--policy", "off")
        assert result["ok"] and result["action"] == "enabled", result
        settle()
        assert not monitors()["eDP-1"]["disabled"], "policy off must wake the panel"
        result = lid("closed", "--policy", "off")
        assert result["ok"] and result["action"] == "none", "policy off never disables"

        # Display changes while the panel is off must not read it as disabled (it would be persisted).
        assert lid("closed")["action"] == "disabled"
        settle()
        probe = subprocess.run([str(binary), "cortetsu-display-probe"], env=henv, text=True, capture_output=True)
        seen = {m["name"]: m for m in json.loads(probe.stdout)["hyprland"]}
        assert seen["eDP-1"]["disabled"] is False and seen["eDP-1"]["width"] == 1920 and seen["eDP-1"]["scale"] == 1.25, seen["eDP-1"]
        assert monitors()["eDP-1"]["disabled"], "the probe reads the lid's state, it does not change the output"
        assert lid("open")["action"] == "enabled"
        settle()

        # The rule is read again: a reload that changed the panel while the state was kept.
        assert lid("closed")["action"] == "disabled"
        settle()
        hyprctl("eval", 'hl.monitor({ output = "eDP-1", mode = "1920x1080", position = "0x0", scale = 1, disabled = false })')
        settle()
        assert not monitors()["eDP-1"]["disabled"]
        assert lid("closed")["action"] == "disabled"
        settle()
        assert lid("open")["action"] == "enabled"
        settle()
        assert monitors()["eDP-1"]["scale"] == 1, "the panel returns as it was last, not as the old state said"
        hyprctl("eval", 'hl.monitor({ output = "eDP-1", mode = "1920x1080", position = "0x0", scale = 1.25 })')
        settle()

        # Waking never waits for a display preview, nor for a journal that cannot be read.
        journal = runtime / "cortetsu-display-preview.json"
        journal.write_text(json.dumps({"active": True, "instance": signature, "deadline": time.time() + 600}))
        result = lid("closed")
        assert result["ok"] and result["action"] == "none" and result["reason"] == "display preview active", result
        journal.unlink()
        for content in (json.dumps({"active": True, "instance": signature, "deadline": time.time() + 600}), "{garbage"):
            assert lid("closed")["action"] == "disabled"
            settle()
            journal.write_text(content)
            hyprctl("output", "remove", "HDMI-A-1")
            settle()
            result = lid("closed")
            assert result["ok"] and result["action"] == "enabled", (content, result)
            settle()
            assert not monitors()["eDP-1"]["disabled"], content
            journal.unlink()
            hyprctl("output", "create", "headless", "HDMI-A-1")
            settle(1)
            hyprctl("eval", 'hl.monitor({ output = "HDMI-A-1", mode = "1920x1080", position = "1536x0", scale = 1 })')
            settle()

        # A state left by another Hyprland is dropped, not obeyed.
        assert lid("closed")["action"] == "disabled"
        state = json.loads((runtime / "cortetsu-display-lid.json").read_text())
        state["instance"] = "another-session"
        (runtime / "cortetsu-display-lid.json").write_text(json.dumps(state))
        result = lid("open")
        assert result["ok"] and result["action"] == "none", result
        print("PASS: lid closed with an external turns the internal panel off and every other case keeps an output on")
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
