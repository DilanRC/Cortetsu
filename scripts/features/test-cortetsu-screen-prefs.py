#!/usr/bin/env python3
"""Overview preferences and per-screen exceptions (OverviewStyle.js, ScreenPrefs.js).

Runs the real JS libraries under node and checks sanitising, inheritance,
recognising a monitor by model and serial across ports, forgetting, and that
the native profile validator accepts exactly the paths the shell can scope.
"""
from __future__ import annotations

import json
import re
import subprocess
import sys
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
MODULES = REPO / "cortetsu/modules"


def js(expression: str):
    overview = (MODULES / "OverviewStyle.js").read_text().replace(".pragma library", "")
    screens = (MODULES / "ScreenPrefs.js").read_text().replace(".pragma library", "")
    screens = screens.replace('.import "OverviewStyle.js" as OverviewStyle', "")
    script = (f"const OverviewStyle = (() => {{ {overview}; return {{ DEFAULTS, LIMITS, CHOICES, clean, sanitise, value }}; }})();\n"
              f"{screens}\nconsole.log(JSON.stringify({expression}));")
    out = subprocess.run(["node", "-e", script], capture_output=True, text=True, check=True).stdout
    return json.loads(out)


def main() -> int:
    failures = []

    def check(cond: bool, label: str) -> None:
        print(("PASS " if cond else "FAIL ") + label)
        if not cond:
            failures.append(label)

    got = js('OverviewStyle.sanitise({maxColumns: 9, cardGap: 17, sort: "nope", previews: "live", hoverLift: true, bogus: 1})')
    check(got == {"maxColumns": 6, "cardGap": 18, "previews": "live"},
          f"overview: clamps, steps, drops defaults, bad choices and unknown keys ({got})")
    check(js('OverviewStyle.sanitise([1])') == {}, "overview: an array is refused")

    dell = '{name: "HDMI-A-1", model: "DELL U2720Q", serialNumber: "7XQ"}'
    moved = '{name: "DP-2", model: "DELL U2720Q", serialNumber: "7XQ"}'
    check(js(f"keyFor({dell})") == "DELL U2720Q 7XQ", "a screen is keyed by model and serial")
    check(js('keyFor({name: "eDP-1", model: "", serialNumber: ""})') == "eDP-1", "without a model, by connector")
    state = f'withOverride(withOverride({{}}, {dell}, "overview.maxColumns", 2), {dell}, "workspacesShown", 40)'
    check(js(f'override({state}, keyFor({moved}), "overview.maxColumns")') == 2,
          "the same monitor on another port finds its exception")
    check(js(f'override({state}, keyFor({moved}), "workspacesShown")') == 20, "values are clamped on write")
    check(js(f'withOverride({{}}, {dell}, "themeId", "washi")') == {}, "only scoped paths can vary per screen")
    check(js(f'withOverride({{}}, {dell}, "overview.scope", "nowhere")') == {}, "a bad value is not stored")
    cleared = js(f'withoutOverride(withoutOverride({state}, "DELL U2720Q 7XQ", "workspacesShown"), "DELL U2720Q 7XQ", "overview.maxColumns")')
    check(cleared == {}, "a screen with no exceptions left is dropped")
    check(js(f'withoutScreen({state}, "DELL U2720Q 7XQ")') == {}, "forgetting a screen drops all of it")
    sanitised = js('sanitise({"A": {label: 3, overrides: {"overview.cardSize": "large", "x": 1}}, "": {overrides: {}}, "B": null})')
    check(sanitised == {"A": {"label": "A", "name": "", "overrides": {"overview.cardSize": "large"}}},
          f"a damaged file keeps only valid entries ({sanitised})")

    scoped = js("SCOPED")
    rust = (REPO / "cortetsu/desktop-runtime-rs/src/theme_profile.rs").read_text()
    native = re.findall(r'"([\w.]+)"', re.search(r"const SCREEN_PATHS[^=]*= &\[(.*?)\];", rust, re.S).group(1))
    check(native == scoped, "the profile validator knows the same per-screen paths")
    native_overview = re.findall(r'"(\w+)"', re.search(r"const OVERVIEW_KEYS[^=]*= &\[(.*?)\];", rust, re.S).group(1))
    check(sorted(native_overview) == sorted(js("Object.keys(OverviewStyle.DEFAULTS)")),
          "the profile validator knows the same Overview keys")

    print(f"\n{len(failures)} failure(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
