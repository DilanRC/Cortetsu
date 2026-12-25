#!/usr/bin/env python3
"""Touchpad gestures chosen in Ajustes reach Hyprland's config.

Runs the real dotfiles/home/.config/hypr/hyprland.lua under lua5.4 with a
recording `hl` table and preferences.json files, and checks:

- Gestures.js and variables.lua agree on the defaults and the limits, and both
  sides on what Hyprland does by itself;
- with nothing chosen the gestures are the ones Cortetsu always had;
- no gesture is registered under one that covers it (Hyprland answers that
  with a configuration error), whatever the file says;
- a value that is not a known form never becomes a gesture, and an action the
  shell runs is only ever a global shortcut, never a command;
- the fingers a touchpad reports are read from the kernel's description.
"""
from __future__ import annotations

import json
import shutil
import subprocess
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
HYPR = REPO / "dotfiles/home/.config/hypr"
JS = (REPO / "cortetsu/modules/Gestures.js").read_text(encoding="utf-8").replace(".pragma library", "")
SHELL = (REPO / "cortetsu/modules/GestureShortcuts.qml").read_text(encoding="utf-8")

HARNESS = r'''
local calls = { config = {}, gesture = {}, exec = {}, sent = {} }
local any
any = setmetatable({}, { __index = function() return any end, __call = function() return any end })
local dsp = setmetatable({ global = function(name) return "global " .. name end }, { __index = function() return any end })
hl = setmetatable({
    config = function(spec) table.insert(calls.config, spec) end,
    gesture = function(spec) table.insert(calls.gesture, spec) end,
    exec_cmd = function(cmd) table.insert(calls.exec, cmd) end,
    dispatch = function(what) if type(what) == "string" then table.insert(calls.sent, what) end end,
    dsp = dsp,
}, { __index = function() return any end })
dofile(os.getenv("HOME") .. "/.config/hypr/hyprland.lua")
local json = require("utils.json")
local out = { gestures = {}, exec = calls.exec }
for _, spec in ipairs(calls.gesture) do
    local entry = { fingers = spec.fingers, direction = spec.direction, mode = spec.mode }
    if type(spec.action) == "function" then
        calls.sent = {}
        spec.action()
        entry.action = calls.sent[1] or "function"
    else
        entry.action = spec.action
    end
    table.insert(out.gestures, entry)
end
for _, spec in ipairs(calls.config) do
    if spec.input then out.touchpad = spec.input.touchpad end
    if spec.gestures then out.distance = spec.gestures.workspace_swipe_distance end
end
print(json.encode(out))
'''


def js(expression: str):
    result = subprocess.run(["node", "-e", f"{JS}\nconsole.log(JSON.stringify({expression}));"],
                            capture_output=True, text=True, check=True)
    return json.loads(result.stdout)


def run(home: Path, prefs: dict | None) -> dict:
    cfg = home / ".config"
    shutil.rmtree(cfg, ignore_errors=True)
    shutil.copytree(HYPR, cfg / "hypr")
    (cfg / "hypr/scheme/current.lua").write_text((HYPR / "scheme/default.lua").read_text())
    (cfg / "cortetsu").mkdir(parents=True)
    if prefs is not None:
        (cfg / "cortetsu/preferences.json").write_text(json.dumps(prefs))
    (home / "harness.lua").write_text(HARNESS)
    result = subprocess.run(["lua5.4", str(home / "harness.lua")], cwd=home,
                            env={"HOME": str(home), "PATH": "/usr/bin"}, capture_output=True, text=True)
    assert result.returncode == 0, result.stderr
    out = json.loads(result.stdout.strip().splitlines()[-1])
    out["by"] = {f"{g['fingers']}:{g['direction']}": g["action"] for g in out["gestures"]}
    return out


COVERS = js("COVERS")


def uncovered(out: dict) -> None:
    keys = [f"{g['fingers']}:{g['direction']}" for g in out["gestures"]]
    assert len(keys) == len(set(keys)), f"registered twice: {keys}"
    for key in keys:
        fingers, direction = key.split(":")
        for wide, narrow in COVERS.items():
            assert not (direction in narrow and f"{fingers}:{wide}" in keys), f"{key} lies under {wide}"


with tempfile.TemporaryDirectory(prefix="cortetsu-gestures-") as tmp:
    home = Path(tmp)

    base = run(home, None)
    assert base["by"] == {"3:up": "special", "3:down": "function", "4:horizontal": "workspace",
                          "4:down": "global cortetsu:gesture-4-down"}, base["by"]
    assert set(base["by"]) == set(js("DEFAULTS")), "Gestures.js and variables.lua name different defaults"
    touchpad = js("TOUCHPAD")
    assert (base["touchpad"]["natural_scroll"], base["touchpad"]["scroll_factor"], base["touchpad"]["tap_to_click"],
            base["touchpad"]["disable_while_typing"], base["distance"]) == (
        touchpad["naturalScroll"], touchpad["scrollFactor"], touchpad["tapToClick"],
        touchpad["disableWhileTyping"], touchpad["swipeDistance"]), "touchpad defaults drifted"

    chosen = {"4:horizontal": "none", "4:left": "media:next", "4:right": "app:org.kde.dolphin",
              "3:up": "surface:overview", "3:down": "none", "5:pinch": "zoom", "5:pinchin": "window:close"}
    out = run(home, {"gestures": js(f"sanitise({json.dumps(chosen)})"),
                     "touchpad": {"naturalScroll": False, "scrollFactor": 0.5, "swipeDistance": 400, "tapToClick": False}})
    assert out["by"] == {"3:up": "global cortetsu:gesture-3-up", "4:left": "global cortetsu:gesture-4-left",
                         "4:right": "global cortetsu:gesture-4-right", "4:down": "global cortetsu:gesture-4-down",
                         "5:pinch": "cursor_zoom"}, out["by"]
    uncovered(out)
    assert (out["touchpad"]["natural_scroll"], out["touchpad"]["tap_to_click"], out["touchpad"]["scroll_factor"],
            out["distance"]) == (False, False, 0.5, 400), out
    shown = {g["key"] for g in js(f"active(sanitise({json.dumps(chosen)}))")}
    assert shown == set(out["by"]), "Ajustes counts other gestures than Hyprland registers"
    assert next(g for g in out["gestures"] if g["direction"] == "pinch")["mode"] == "live"

    # A file written by hand: what is not a gesture is left out on both sides.
    broken = {"3:up": "foo", "5:right": "rm -rf ~", "3:sideways": "special", "9:up": "special", "4:down": 7, "4:horizontal": "special",
              "3:down": "app:", "5:up": "surface:wallpaperManager", "5:down": "app:a:b", "3:left": "workspace", "4:up": "app:../../x y", "3:pinch": "lock", "5:left": "media:next"}
    out = run(home, {"gestures": broken, "touchpad": {"scrollFactor": 90, "swipeDistance": "x", "naturalScroll": 1}})
    assert out["by"] == {**base["by"], "5:left": "global cortetsu:gesture-5-left"}, out["by"]
    assert out["touchpad"]["scroll_factor"] == 2 and out["distance"] == 700 and out["touchpad"]["natural_scroll"] is True
    assert js(f"sanitise({json.dumps(broken)})") == {"5:left": "media:next"}

    # One action after another: Lua keeps its own list, and it must be the same.
    for action in js("SHELL") + ["special", "specialClose", "app:org.demo.Claves"]:
        assert "5:up" in run(home, {"gestures": {"5:up": action}})["by"], f"hyprland.lua does not know {action}"

    for key, option in (("scrollFactor", "scroll_factor"), ("swipeDistance", None)):
        low, high, step = js(f"LIMITS.{key}")
        for value in (low - step, low, low + 1.3 * step, high, high + step):
            out = run(home, {"touchpad": {key: value}})
            applied = out["touchpad"][option] if option else out["distance"]
            wanted = js(f"touchpad(sanitiseTouchpad({{ {key}: {value} }}), '{key}')")
            assert abs(applied - wanted) < 1e-9, f"{key} {value}: {applied} in Hyprland, {wanted} in Ajustes"

    for prefs in ({"gestures": []}, {"gestures": "x", "touchpad": 3}):
        assert run(home, prefs)["by"] == base["by"], prefs

    every = {f"{fingers}:{direction}": "lock" if direction not in COVERS else {"horizontal": "workspace", "pinch": "zoom"}[direction]
             for fingers in js("FINGERS") for direction in js("DIRECTIONS")}
    uncovered(run(home, {"gestures": every}))

# What the page keeps: only what differs from the defaults.
assert js('withAction({}, "3:up", "special")') == {}
assert js('withAction({"3:up": "lock"}, "3:up", "special")') == {}
assert js('withAction({}, "3:up", "none")') == {"3:up": "none"}
assert js('sanitiseTouchpad({naturalScroll: true, scrollFactor: 0.31, tapToClick: false})') == {"tapToClick": False}

# Every action of the list has somebody who carries it out.
native = (HYPR / "hyprland/gestures.lua").read_text()
for action in js("NATIVE"):
    assert f"\n    {action} " in native, f"{action} is said to be Hyprland's and gestures.lua does not have it"
kinds = {action.split(":")[0] for action in js("SHELL")}
for kind in kinds | {"app"}:
    assert f'case "{kind}":' in SHELL, f"nobody runs {kind}"
surfaces = (REPO / "cortetsu/modules/SurfaceRegistry.js").read_text()
for action in js("SHELL"):
    if action.startswith("surface:"):
        assert f'name: "{action[8:]}"' in surfaces, action

ELAN = """I: Bus=0018 Vendor=04f3
N: Name="ELAN Touchpad"
B: PROP=5
B: KEY=e520 10000 0 0 0 0

N: Name="Keyboard"
B: PROP=0
B: KEY=402000000 3803078f800d001 feffffdfffefffff fffffffffffffffe
"""
fingers = lambda text: js(f"touchpadFingers({json.dumps(text)})")
assert fingers(ELAN) == 5, "five fingers"
assert fingers(ELAN.replace("e520", "e420")) == 4, "four fingers"
assert fingers(ELAN.replace("e520", "6420")) == 3, "three fingers"
assert fingers(ELAN.split("\n\n")[1]) == 0 and fingers("") == 0, "no touchpad"
assert fingers(ELAN.replace("e520", "e521")) == 0, "a drawing tablet is not a touchpad"

print("PASS: touchpad gestures are what Ajustes says, without one hiding another")
