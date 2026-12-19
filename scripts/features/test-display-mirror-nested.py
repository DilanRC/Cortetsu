#!/usr/bin/env python3
"""Nested Hyprland: Duplicar <origen> en <destino> through the display transaction (I-3).

`cortetsu-display-transaction preview` (display.rs) carries an output's `mirror`
field to the Hyprland 0.57 Lua rule key `mirror` (the rule key is `mirror`, but
`hyprctl monitors` reports `mirrorOf` as the id of the source, and the output
reports the source's position, not its own). Two headless outputs named like the
real ones (eDP-1, HDMI-A-1); nothing touches the desktop's compositor.

Cases: a destination or source that does not exist, an output duplicating itself,
a chain, a duplicate from an output that is off, are all rejected before anything
changes (no journal, no mirror); duplicating HDMI-A-1 on eDP-1 applies in one eval
without an overlap notice, the probe names the source and keeps the rule position,
confirm keeps it, the timer reverts it (and the position comes back), `revert`
reverts it, and stopping a duplicate from a kept state clears it with an explicit
empty mirror (control: omitting the key keeps the old mirror, the reason). Lid:
a panel that is the destination goes off with the lid and comes back duplicating;
an output duplicating the panel keeps the panel on. Hotplug: the source leaving
must not leave the destination without a picture.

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
case "$(cat "$LID_FILE")" in
  closed) echo '{"type":"b","data":true}' ;;
  *) echo '{"type":"b","data":false}' ;;
esac
"""


# Multi-line like the managed blocks of the real hypr-user.lua (the display code reads them by line).
USER_RULES = (
    'hl.monitor({\n    output = "eDP-1",\n    mode = "1920x1080",\n    position = "0x0",\n    scale = 1,\n})\n'
    'hl.monitor({\n    output = "HDMI-A-1",\n    mode = "1920x1080",\n    position = "1920x0",\n    scale = 1,\n})\n')


def runtime_binary() -> Path:
    if os.environ.get("CORTETSU_HARDWARE_RUNTIME"):
        return Path(os.environ["CORTETSU_HARDWARE_RUNTIME"])
    for candidate in (ROOT / "dist/native/cortetsu-hardware-runtime",
                      ROOT / "cortetsu/hardware-runtime-rs/target/release/cortetsu-hardware-runtime",
                      ROOT / "cortetsu/hardware-runtime-rs/target/debug/cortetsu-hardware-runtime"):
        if candidate.is_file():
            return candidate
    raise SystemExit("ERROR: build the hardware runtime (scripts/build-native.sh) first")


def main() -> int:
    binary = runtime_binary()
    base = Path(tempfile.mkdtemp(prefix="cdd", dir="/tmp"))
    runtime = Path(tempfile.mkdtemp(prefix="czd", dir="/tmp"))
    compositor = None
    try:
        config = base / "home/.config/hypr"
        config.mkdir(parents=True)
        (config / "hyprland.lua").write_text(
            "hl.config({ debug = { disable_logs = false } })\n"
            'hl.monitor({ output = "WAYLAND-1", mode = "preferred", position = "0x4000", scale = 1 })\n'
            'dofile(os.getenv("HOME") .. "/.config/hypr/hypr-user.lua")\n')
        user_file = config / "hypr-user.lua"
        user_file.write_text(
            USER_RULES)
        fakes = base / "fakes"
        fakes.mkdir()
        (fakes / "busctl").write_text(FAKE_BUSCTL)
        (fakes / "busctl").chmod(0o755)
        lid_file = base / "lid"
        lid_file.write_text("open")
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
        log = runtime / "hypr" / signature / "hyprland.log"
        henv = {**os.environ, "XDG_RUNTIME_DIR": str(runtime), "HYPRLAND_INSTANCE_SIGNATURE": signature,
                "HOME": str(base / "home"), "PATH": f"{fakes}:{os.environ['PATH']}",
                "LID_FILE": str(lid_file), "CORTETSU_HYPRCTL": "/usr/bin/hyprctl"}

        def hyprctl(*args: str) -> str:
            return subprocess.run(["/usr/bin/hyprctl", *args], env=henv, text=True, capture_output=True, check=True).stdout

        def monitors() -> dict:
            return {m["name"]: m for m in json.loads(hyprctl("monitors", "all", "-j"))}

        def mirror_of(name: str) -> str:
            """The source's name, '' when the output duplicates nothing."""
            listing = monitors()
            ident = str(listing[name]["mirrorOf"])
            if ident == "none":
                return ""
            return next(n for n, m in listing.items() if str(m["id"]) == ident)

        def tx(*args: str) -> dict:
            result = subprocess.run([str(binary), "cortetsu-display-transaction", *args], env=henv, text=True,
                                    capture_output=True)
            assert result.stdout.strip(), f"{args[0]} printed nothing: {result.stderr}"
            return {**json.loads(result.stdout), "_code": result.returncode}

        def candidate(**mirrors: str) -> str:
            """Both outputs side by side; `mirrors` maps an output (HDMI/EDP) to the source it duplicates."""
            # The page always says whether an output duplicates ("" = no); a key left out keeps it.
            edp = {"name": "eDP-1", "x": 0, "y": 0, "mirror": ""}
            hdmi = {"name": "HDMI-A-1", "x": 1920, "y": 0, "mirror": ""}
            if "edp" in mirrors:
                edp["mirror"] = mirrors["edp"]
            if "hdmi" in mirrors:
                hdmi["mirror"] = mirrors["hdmi"]
            for off in ("edp_off", "hdmi_off"):
                if off in mirrors:
                    (edp if off == "edp_off" else hdmi)["enabled"] = False
            return json.dumps({"outputs": [edp, hdmi]})

        def lid(state: str) -> dict:
            lid_file.write_text(state)
            result = subprocess.run([str(binary), "cortetsu-display-transaction", "lid"], env=henv, text=True,
                                    capture_output=True)
            return {**json.loads(result.stdout), "_code": result.returncode}

        def probe() -> dict:
            out = subprocess.run([str(binary), "cortetsu-display-probe"], env=henv, text=True, capture_output=True)
            return {m["name"]: m for m in json.loads(out.stdout)["hyprland"]}

        def overlaps() -> int:
            return log.read_text(errors="replace").count("detected overlap")

        def settle(seconds: float = 0.6) -> None:
            time.sleep(seconds)

        journal = runtime / "cortetsu-display-preview.json"

        def stopped() -> None:
            assert not journal.exists(), "a preview journal was left"
            assert not (runtime / "cortetsu-display-mirror.json").exists(), "mirror state left behind"

        def layout() -> None:
            # A reload (persist, sync) brings the nested compositor's own output back: off again.
            hyprctl("eval", 'hl.monitor({ output = "WAYLAND-1", disabled = true })')
            hyprctl("eval",
                    'hl.monitor({ output = "eDP-1", mode = "1920x1080", position = "0x0", scale = 1, mirror = "" })\n'
                    'hl.monitor({ output = "HDMI-A-1", mode = "1920x1080", position = "1920x0", scale = 1, mirror = "" })')
            settle()

        time.sleep(1.5)
        hyprctl("output", "create", "headless", "eDP-1")
        hyprctl("output", "create", "headless", "HDMI-A-1")
        settle(1)
        hyprctl("eval", 'hl.monitor({ output = "WAYLAND-1", disabled = true })')
        layout()
        assert mirror_of("eDP-1") == "" and mirror_of("HDMI-A-1") == ""
        assert probe()["eDP-1"]["mirror_of"] == "", probe()["eDP-1"]

        # 1. Rejected before anything is applied.
        rejected = {
            "unknown source": (candidate(edp="HDMI-9"), "not currently known"),
            "itself": (candidate(edp="eDP-1"), "cannot duplicate itself"),
            "chain": (candidate(edp="HDMI-A-1", hdmi="eDP-1"), "chains are not allowed"),
            "source off": (candidate(edp="HDMI-A-1", hdmi_off=""), "is off"),
        }
        for label, (text, expected) in rejected.items():
            result = tx("preview", "--candidate", text)
            assert not result["ok"] and expected in json.dumps(result), (label, result)
            assert mirror_of("eDP-1") == "" and mirror_of("HDMI-A-1") == "", label
            stopped()
        # The destination does not exist at all: the planner refuses the output itself.
        result = tx("preview", "--candidate", json.dumps({"outputs": [{"name": "DP-9", "mirror": "HDMI-A-1"}]}))
        assert not result["ok"], result
        stopped()
        # Control: Hyprland itself accepts nonsense silently (the reason the planner must refuse it first).
        hyprctl("eval", 'hl.monitor({ output = "eDP-1", mirror = "NOPE" })')
        settle(0.3)
        assert mirror_of("eDP-1") == "", "control: a mirror of an unknown output is ignored without an error"

        # 2. Duplicate HDMI-A-1 on eDP-1: one eval, no overlap notice, the source name read back.
        before = overlaps()
        result = tx("preview", "--timeout", "8", "--candidate", candidate(edp="HDMI-A-1"))
        assert result["ok"] and result.get("preview"), result
        settle()
        assert mirror_of("eDP-1") == "HDMI-A-1" and mirror_of("HDMI-A-1") == "", (mirror_of("eDP-1"), mirror_of("HDMI-A-1"))
        assert overlaps() == before, "an explicit duplicate is not an overlap"
        seen = probe()
        assert seen["eDP-1"]["mirror_of"] == "HDMI-A-1" and seen["HDMI-A-1"]["mirror_of"] == "", seen["eDP-1"]
        # eDP-1 reports the source's position (1920); its own rule position (0) survives in the probe.
        assert monitors()["eDP-1"]["x"] == 1920 and seen["eDP-1"]["x"] == 0, (monitors()["eDP-1"]["x"], seen["eDP-1"]["x"])
        status = tx("status")
        assert status["active"] and status["candidate"]["outputs"][0]["mirror"] == "HDMI-A-1", status
        # A second preview while this one runs is refused.
        assert not tx("preview", "--candidate", candidate())["ok"]
        assert mirror_of("eDP-1") == "HDMI-A-1"

        # 3. Not confirmed: the timer takes the duplicate away and eDP-1 returns to its own place.
        deadline = time.monotonic() + 20
        while time.monotonic() < deadline and journal.exists():
            time.sleep(0.3)
        settle()
        assert not journal.exists(), "the watchdog did not finish"
        assert mirror_of("eDP-1") == "", "the timer must remove the duplicate"
        assert monitors()["eDP-1"]["x"] == 0 and monitors()["HDMI-A-1"]["x"] == 1920, (monitors()["eDP-1"]["x"], monitors()["HDMI-A-1"]["x"])
        stopped()

        # 4. Explicit revert.
        assert tx("preview", "--timeout", "30", "--candidate", candidate(hdmi="eDP-1"))["ok"]
        settle()
        assert mirror_of("HDMI-A-1") == "eDP-1", "the other direction works too"
        reverted = tx("revert")
        assert reverted["ok"] and reverted["reverted"], reverted
        settle()
        assert mirror_of("HDMI-A-1") == "" and monitors()["HDMI-A-1"]["x"] == 1920, monitors()["HDMI-A-1"]["x"]
        stopped()

        # 5. Confirmed: it stays; stopping it later sends an explicit empty mirror.
        assert tx("preview", "--timeout", "30", "--candidate", candidate(edp="HDMI-A-1"))["ok"]
        confirmed = tx("confirm")
        assert confirmed["ok"] and confirmed["confirmed"], confirmed
        settle()
        assert mirror_of("eDP-1") == "HDMI-A-1" and not journal.exists()
        assert (runtime / "cortetsu-display-mirror.json").exists(), "the rule position is remembered while it duplicates"
        assert probe()["eDP-1"]["x"] == 0
        # The proposal read back from the probe still says what is happening.
        assert tx("preview", "--timeout", "30", "--candidate", candidate())["ok"]
        settle()
        assert mirror_of("eDP-1") == "", "no mirror key: the plan clears it explicitly"
        assert monitors()["eDP-1"]["x"] == 0 and monitors()["HDMI-A-1"]["x"] == 1920
        assert tx("confirm")["ok"]
        stopped()
        # Control (why): a rule without the key keeps the old mirror.
        hyprctl("eval", 'hl.monitor({ output = "eDP-1", mode = "1920x1080", position = "0x0", scale = 1, mirror = "HDMI-A-1" })')
        settle(0.3)
        hyprctl("eval", 'hl.monitor({ output = "eDP-1", mode = "1920x1080", position = "0x0", scale = 1 })')
        settle(0.3)
        assert mirror_of("eDP-1") == "HDMI-A-1", "control: omitting mirror keeps it"
        layout()
        assert mirror_of("eDP-1") == ""

        # 5b. A partial candidate (a colour profile, a preview that names one output) keeps the live duplicate.
        assert tx("preview", "--timeout", "30", "--candidate", candidate(edp="HDMI-A-1"))["ok"]
        assert tx("confirm")["ok"]
        settle()
        sidecar = runtime / "cortetsu-display-mirror.json"
        assert json.loads(sidecar.read_text())["outputs"]["eDP-1"]["x"] == 0
        partial = tx("preview", "--timeout", "30", "--candidate", json.dumps({"outputs": [{"name": "eDP-1", "cm": "srgb"}]}))
        assert partial["ok"], partial
        settle()
        assert mirror_of("eDP-1") == "HDMI-A-1", "a candidate without the mirror key must not cut the duplicate"
        assert tx("confirm")["ok"]
        # ... and one that names only the source does not make the state forget the destination.
        assert tx("preview", "--timeout", "30", "--candidate", json.dumps({"outputs": [{"name": "HDMI-A-1", "scale": 1}]}))["ok"]
        assert tx("confirm")["ok"]
        settle()
        assert mirror_of("eDP-1") == "HDMI-A-1" and "eDP-1" in json.loads(sidecar.read_text())["outputs"], "remembered position lost"
        assert probe()["eDP-1"]["x"] == 0
        # After a restart the kept state is gone: the position of the saved rule says where it goes back to.
        sidecar.unlink()
        assert probe()["eDP-1"]["x"] == 0, "without kept state the probe reads the saved rule position (hypr-user.lua)"

        # 5c. Off clears the duplicate: no hidden mirror comes back with «Extender».
        solo = json.dumps({"outputs": [{"name": "eDP-1", "enabled": False, "mirror": ""}, {"name": "HDMI-A-1", "x": 0, "y": 0, "mirror": ""}]})
        assert tx("preview", "--timeout", "30", "--candidate", solo)["ok"]
        assert tx("confirm")["ok"]
        settle()
        assert monitors()["eDP-1"]["disabled"]
        assert tx("preview", "--timeout", "30", "--candidate", candidate())["ok"]
        assert tx("confirm")["ok"]
        settle()
        assert not monitors()["eDP-1"]["disabled"] and mirror_of("eDP-1") == "", f"residual mirror after Solo externa -> Extender: {mirror_of('eDP-1')!r}"
        assert monitors()["eDP-1"]["x"] == 0 and monitors()["HDMI-A-1"]["x"] == 1920
        stopped()

        # 5d. Save (persist) with a live duplicate; sync; reload with an unsaved one.
        def persist(text: str) -> dict:
            out = subprocess.run([str(binary), "cortetsu-display-persist", "persist", "--candidate", text], env=henv,
                                 text=True, capture_output=True)
            return {**json.loads(out.stdout), "_code": out.returncode}

        assert tx("preview", "--timeout", "30", "--candidate", candidate(edp="HDMI-A-1"))["ok"]
        assert tx("confirm")["ok"]
        settle()
        saved = persist(candidate(edp="HDMI-A-1"))
        print("persist with a live duplicate:", {k: saved.get(k) for k in ("ok", "persisted", "error", "rolled_back")})
        settle(1.5)
        assert saved["ok"] and saved["persisted"], saved
        assert 'mirror = "HDMI-A-1"' in user_file.read_text(), user_file.read_text()
        assert mirror_of("eDP-1") == "HDMI-A-1", "the saved duplicate survives the reload"
        assert probe()["eDP-1"]["x"] == 0
        # Saving «no duplicate» removes the key and the duplicate.
        saved = persist(candidate())
        settle(1.5)
        assert saved["ok"] and saved["persisted"] and "mirror" not in user_file.read_text(), (saved, user_file.read_text())
        assert mirror_of("eDP-1") == "" and monitors()["eDP-1"]["x"] == 0
        # Reload with an unsaved duplicate: Hyprland re-reads the rules and drops it (measured).
        assert tx("preview", "--timeout", "30", "--candidate", candidate(edp="HDMI-A-1"))["ok"]
        assert tx("confirm")["ok"]
        settle()
        subprocess.run(["/usr/bin/hyprctl", "reload"], env=henv, capture_output=True)
        settle(1.5)
        print("reload with an unsaved duplicate -> mirrorOf:", monitors()["eDP-1"]["mirrorOf"])
        assert mirror_of("eDP-1") == "", "an unsaved duplicate does not survive a reload"
        assert probe()["eDP-1"]["mirror_of"] == "" and probe()["eDP-1"]["x"] == 0, "the stale kept state must be ignored"
        # sync (workspace policy) with a live unsaved duplicate.
        assert tx("preview", "--timeout", "30", "--candidate", candidate(edp="HDMI-A-1"))["ok"]
        assert tx("confirm")["ok"]
        settle()
        out = subprocess.run([str(binary), "cortetsu-display-workspaces", "sync", "--candidate", candidate(edp="HDMI-A-1")],
                             env=henv, text=True, capture_output=True)
        settle(1.5)
        synced = json.loads(out.stdout)
        print("sync with a live duplicate:", {k: synced.get(k) for k in ("ok", "synced", "error", "rolled_back")}, "mirrorOf:", monitors()["eDP-1"]["mirrorOf"])
        assert synced["ok"] and mirror_of("eDP-1") == "HDMI-A-1", f"sync must not drop a live duplicate: {synced}"
        assert tx("preview", "--timeout", "30", "--candidate", candidate())["ok"]
        assert tx("confirm")["ok"]
        settle()
        user_file.write_text(
            USER_RULES)
        layout()
        stopped()

        # 6. Lid. The panel is the destination: it goes off with the lid and comes back duplicating.
        assert tx("preview", "--timeout", "30", "--candidate", candidate(edp="HDMI-A-1"))["ok"]
        assert tx("confirm")["ok"]
        settle()
        result = lid("closed")
        assert result["ok"] and result["action"] == "disabled", result
        settle()
        assert monitors()["eDP-1"]["disabled"] and not monitors()["HDMI-A-1"]["disabled"]
        seen = probe()["eDP-1"]
        assert seen["disabled"] is False and seen["mirror_of"] == "HDMI-A-1", "the probe reads the panel as it was"
        saved_rule = json.loads((runtime / "cortetsu-display-lid.json").read_text())["rule"]
        assert (saved_rule["x"], saved_rule["mirror"]) == (0, "HDMI-A-1"), f"the saved rule has the panel's own place, not the source's: {saved_rule}"
        result = lid("open")
        assert result["ok"] and result["action"] == "enabled", result
        settle()
        assert mirror_of("eDP-1") == "HDMI-A-1", f"the panel returns duplicating: {mirror_of('eDP-1')!r}"
        assert probe()["eDP-1"]["x"] == 0, "and its own place (0), not the source's (1920), is what it keeps"
        assert tx("preview", "--timeout", "30", "--candidate", candidate())["ok"] and tx("confirm")["ok"]
        settle()
        assert monitors()["eDP-1"]["x"] == 0 and mirror_of("eDP-1") == "", monitors()["eDP-1"]["x"]
        assert tx("preview", "--timeout", "30", "--candidate", candidate(edp="HDMI-A-1"))["ok"] and tx("confirm")["ok"]
        settle()
        # The source leaves with the lid closed: the panel wakes alone instead of showing nothing.
        result = lid("closed")
        assert result["action"] == "disabled", result
        settle()
        hyprctl("output", "remove", "HDMI-A-1")
        settle()
        result = lid("closed")
        assert result["ok"] and result["action"] == "enabled", result
        settle()
        assert not monitors()["eDP-1"]["disabled"] and mirror_of("eDP-1") == "", (monitors()["eDP-1"], mirror_of("eDP-1"))
        lid_file.write_text("open")
        hyprctl("output", "create", "headless", "HDMI-A-1")
        settle(1)
        layout()

        # An output duplicating the panel: the lid closing must not take away its only source.
        assert tx("preview", "--timeout", "30", "--candidate", candidate(hdmi="eDP-1"))["ok"]
        assert tx("confirm")["ok"]
        settle()
        result = lid("closed")
        assert result["ok"] and result["action"] == "none", result
        assert not monitors()["eDP-1"]["disabled"] and mirror_of("HDMI-A-1") == "eDP-1", "the panel stays on"
        lid_file.write_text("open")

        # 7. Hotplug: the source leaves while the destination duplicates it.
        layout()
        assert tx("preview", "--timeout", "30", "--candidate", candidate(edp="HDMI-A-1"))["ok"]
        assert tx("confirm")["ok"]
        settle()
        hyprctl("output", "remove", "HDMI-A-1")
        settle(1)
        left = monitors()
        print("hotplug: after the source left:", {n: (m["disabled"], m["mirrorOf"], m["x"], m["width"]) for n, m in left.items()})
        assert "eDP-1" in left and not left["eDP-1"]["disabled"], "the destination must still be an active output"
        assert left["eDP-1"]["mirrorOf"] == "none", f"a duplicate of a gone output must not linger: {left['eDP-1']['mirrorOf']}"
        hyprctl("output", "create", "headless", "HDMI-A-1")
        settle(1)
        back = monitors()
        print("hotplug: after the source came back:", {n: (m["disabled"], m["mirrorOf"], m["x"]) for n, m in back.items()})
        assert not back["eDP-1"]["disabled"] and not back["HDMI-A-1"]["disabled"]
        # Measured on headless outputs: the rule outlives the output, so the duplicate returns with it.
        assert mirror_of("eDP-1") == "HDMI-A-1", f"the duplicate must come back with its source: {mirror_of('eDP-1')!r}"
        print("PASS: Duplicar origen en destino: plan, vista previa, temporizador, revert, tapa y hotplug")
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
