#!/usr/bin/env python3
"""Window look and motion from Ajustes reach Hyprland's config.

Runs the real dotfiles/home/.config/hypr/hyprland.lua under lua5.4 with a
recording `hl` table, against preferences.json files written the way
CortetsuConfig writes them, and checks:

- WindowStyle.js DEFAULTS mirror variables.lua and its LIMITS match the Lua
  limits, so Settings shows what Hyprland uses;
- overrides, clamping, unknown keys, reduced motion and the motion scale end
  up in the hl.config / hl.animation calls;
- a broken preferences.json keeps variables.lua and raises a notice;
- WindowStyle.sanitise drops defaults, unknown keys and bad types.
"""
from __future__ import annotations

import json
import re
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
HYPR = REPO / "dotfiles/home/.config/hypr"
JS = REPO / "cortetsu/modules/WindowStyle.js"

# variables.lua name for each WindowStyle key.
VARIABLE = {
    "gapsIn": "windowGapsIn", "gapsOut": "windowGapsOut", "gapsWorkspaces": "workspaceGaps",
    "borderSize": "windowBorderSize", "rounding": "windowRounding", "opacity": "windowOpacity",
    "blurEnabled": "blurEnabled", "blurSize": "blurSize", "blurPasses": "blurPasses",
    "shadowEnabled": "shadowEnabled", "animationsEnabled": "animationsEnabled",
}

HARNESS = r'''
local calls = { config = {}, animation = {}, exec = {}, window_rule = {} }
local function record(kind) return function(spec) table.insert(calls[kind], spec); return {} end end
-- Anything else in hl is callable and indexable to any depth.
local any
any = setmetatable({}, { __index = function() return any end, __call = function() return any end })
hl = setmetatable({
    config = record("config"),
    animation = record("animation"),
    window_rule = record("window_rule"),
    exec_cmd = function(cmd) table.insert(calls.exec, cmd) end,
}, { __index = function() return any end })
dofile(os.getenv("HOME") .. "/.config/hypr/hyprland.lua")
local vars = require("variables")
local json = require("utils.json")
local out = { vars = {}, animations = {}, enabled = nil, exec = calls.exec, private = {} }
for _, spec in ipairs(calls.window_rule) do
    if spec.no_screen_share then table.insert(out.private, spec.match.class) end
end
for _, name in ipairs({ "windowGapsIn", "windowGapsOut", "workspaceGaps", "windowBorderSize",
    "windowRounding", "windowOpacity", "blurEnabled", "blurSize", "blurPasses", "shadowEnabled",
    "animationsEnabled", "animationScale" }) do out.vars[name] = vars[name] end
for _, spec in ipairs(calls.animation) do out.animations[spec.leaf] = spec.speed end
for _, spec in ipairs(calls.config) do
    if spec.animations then out.enabled = spec.animations.enabled end
    if spec.general and spec.general.gaps_in then out.gaps_in = spec.general.gaps_in end
    if spec.decoration and spec.decoration.rounding then out.rounding = spec.decoration.rounding end
end
print(json.encode(out))
'''


def js_object(name: str) -> dict:
    text = JS.read_text()
    body = re.search(rf"var {name} = (\{{.*?\}});", text, re.S).group(1)
    body = re.sub(r"(\w+):", r'"\1":', body)
    return json.loads(body)


def lua_defaults() -> dict:
    text = (HYPR / "variables.lua").read_text()
    out = {}
    for key, name in VARIABLE.items():
        raw = re.search(rf"^\s*{name}\s*=\s*([^,]+),", text, re.M).group(1).strip()
        out[key] = raw == "true" if raw in ("true", "false") else float(raw)
    return out


def run(home: Path, prefs) -> dict:
    cfg = home / ".config"
    shutil.rmtree(cfg, ignore_errors=True)
    shutil.copytree(HYPR, cfg / "hypr", symlinks=False)
    (cfg / "hypr/scheme/current.lua").write_text((HYPR / "scheme/default.lua").read_text())
    (cfg / "cortetsu").mkdir(parents=True)
    if prefs is not None:
        (cfg / "cortetsu/preferences.json").write_text(prefs if isinstance(prefs, str) else json.dumps(prefs))
    harness = home / "harness.lua"
    harness.write_text(HARNESS)
    env = {"HOME": str(home), "PATH": "/usr/bin"}
    result = subprocess.run(["lua5.4", str(harness)], cwd=home, env=env, capture_output=True, text=True)
    if result.returncode != 0:
        raise AssertionError(f"lua failed: {result.stderr}")
    return json.loads(result.stdout.strip().splitlines()[-1])


def sanitise(value) -> dict:
    script = JS.read_text().replace(".pragma library", "") + f"\nconsole.log(JSON.stringify(sanitise({json.dumps(value)})));"
    return json.loads(subprocess.run(["node", "-e", script], capture_output=True, text=True, check=True).stdout)


def main() -> int:
    failures = []

    def check(cond: bool, label: str) -> None:
        print(("PASS " if cond else "FAIL ") + label)
        if not cond:
            failures.append(label)

    defaults = js_object("DEFAULTS")
    check(defaults == lua_defaults(), "WindowStyle.js DEFAULTS mirror variables.lua")
    limits = js_object("LIMITS")
    lua = (HYPR / "hyprland.lua").read_text()
    for key, (low, high, step) in limits.items():
        spec = re.search(rf'{key}\s*=\s*\{{ "\w+", ([\d.]+), ([\d.]+), ([\d.]+) \}}', lua)
        check(spec is not None and [float(x) for x in spec.groups()] == [low, high, step], f"Lua limits for {key}")

    with tempfile.TemporaryDirectory() as tmp:
        home = Path(tmp)
        base = run(home, None)
        check(base["vars"]["windowGapsIn"] == 5 and base["enabled"] is True and base["exec"] == [], "no preferences: variables.lua stands")
        check(base["animations"]["windowsIn"] == 5, "no preferences: animation speeds unchanged")

        out = run(home, {"windows": {"gapsIn": 12, "rounding": 99, "opacity": 0.3, "blurEnabled": False,
                                     "shadowEnabled": "no", "unknown": 4}, "motionScale": 2})
        v = out["vars"]
        check(v["windowGapsIn"] == 12 and out["gaps_in"] == 12, "gapsIn reaches general.gaps_in")
        check(v["windowRounding"] == 30 and out["rounding"] == 30, "rounding is clamped to 30")
        check(abs(v["windowOpacity"] - 0.6) < 1e-9, "opacity is clamped to 0.6")
        check(v["blurEnabled"] is False, "blur switch applied")
        check(v["shadowEnabled"] is True, "a non-boolean switch is ignored")
        check(out["animations"]["windowsIn"] == 10 and out["animations"]["fade"] == 12, "motion scale doubles Hyprland speeds")

        out = run(home, {"reducedMotion": True, "windows": {"animationsEnabled": True}})
        check(out["enabled"] is False, "reduced motion turns compositor animations off")

        out = run(home, {"privateApps": ["org.keepassxc.KeePassXC", "Año (x) 1+", "", 7, "a\nb", "x" * 201]})
        check(out["private"] == [r"^(org\.keepassxc\.KeePassXC)$", r"^(Año\ \(x\)\ 1\+)$"],
              "private applications become literal rules; empty, long, broken and non-text ones do not")
        check(run(home, {"privateApps": "org.gnome.Foo"})["private"] == [] == base["private"], "no list, no rule")
        out = run(home, '{"privateApps": ["org.a", "b c"] "windows": {}}')
        check(out["private"] == [r"^(org\.a)$", r"^(b\ c)$"] and len(out["exec"]) == 1, "a missing comma does not uncover them")

        out = run(home, "{not json")
        check(out["vars"]["windowGapsIn"] == 5 and len(out["exec"]) == 1 and "Ventanas" in out["exec"][0],
              "broken preferences.json keeps defaults and notifies")

    check(sanitise({"gapsIn": 5, "rounding": 7.4, "opacity": 0.951, "bogus": 1, "blurEnabled": "x"}) == {"rounding": 7},
          "sanitise drops defaults, rounds steps and rejects unknown keys and types")
    check(sanitise([1, 2]) == {}, "sanitise rejects an array")

    print(f"\n{len(failures)} failure(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
