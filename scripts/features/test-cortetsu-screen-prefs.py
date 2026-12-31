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
    screens = screens.replace('.import "HubAnchor.js" as HubAnchor', "")
    screens = screens.replace('.import "SurfaceRegistry.js" as SurfaceRegistry', "")
    screens = screens.replace('.import "HubLayout.js" as HubLayout', "")
    layout = (MODULES / "HubLayout.js").read_text().replace(".pragma library", "")
    registry = (MODULES / "SurfaceRegistry.js").read_text().replace(".pragma library", "")
    anchor = (MODULES / "HubAnchor.js").read_text().replace(".pragma library", "")
    script = (f"const OverviewStyle = (() => {{ {overview}; return {{ DEFAULTS, LIMITS, CHOICES, clean, sanitise, value }}; }})();\n"
              f"const HubAnchor = (() => {{ {anchor}; return {{ valid, normalize }}; }})();\n"
              f"const SurfaceRegistry = (() => {{ {registry}; return {{ isVariant }}; }})();\n"
              f"const HubLayout = (() => {{ {layout}; return {{ order, hidden, PARTS }}; }})();\n"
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

    # The Hub's place moves from per-connector maps to screen exceptions.
    legacy = '{anchors: {"HDMI-A-1": "top-right", "DP-9": "middle-left"}, offsets: {"HDMI-A-1": 40}, positions: {"HDMI-A-1": 0.25}}'
    adopted = js(f"adoptHubLegacy({{}}, {dell}, {legacy})")
    check(adopted["changed"] and adopted["screens"]["DELL U2720Q 7XQ"]["overrides"]
          == {"bottomHub.anchor": "top-right", "bottomHub.offset": 40, "bottomHub.position": 0.25},
          f"legacy Hub entries of a connected screen become its exceptions ({adopted['screens']})")
    check(adopted["legacy"] == {"anchors": {"DP-9": "middle-left"}, "offsets": {}, "positions": {}},
          "adopted entries leave the legacy maps; a connector not seen keeps its entry")
    check(js(f'override(adoptHubLegacy({{}}, {dell}, {legacy}).screens, keyFor({moved}), "bottomHub.anchor")') == "top-right",
          "the adopted Hub place follows the monitor to another port")
    own = f'withOverride({{}}, {dell}, "bottomHub.anchor", "top-left")'
    kept = js(f"adoptHubLegacy({own}, {dell}, {legacy})")
    check(kept["screens"]["DELL U2720Q 7XQ"]["overrides"]["bottomHub.anchor"] == "top-left"
          and "HDMI-A-1" not in kept["legacy"]["anchors"],
          "an exception the screen already has wins over the legacy entry, which is dropped")
    check(js(f"adoptHubLegacy({{}}, {dell}, {{}}).changed") is False, "nothing to adopt changes nothing")
    check(js(f'withOverride({{}}, {dell}, "bottomHub.anchor", "nowhere")') == {}, "an unknown anchor is not stored")
    check(js(f'override(withOverride({{}}, {dell}, "bottomHub.offset", 99999), keyFor({dell}), "bottomHub.offset")') == 8192,
          "a Hub offset is clamped")
    check(js(f'withOverride({{}}, {dell}, "bottomHub.position", 1.5)') == {}, "a Hub point off the edge is refused")

    # OSD edge, notification popups and transparency (ADR-010 extension).
    sankey = '{name: "HDMI-A-1", model: "AAA", serialNumber: ""}'
    check(js(f'override(withOverride({{}}, {sankey}, "osd.position", "bottom"), "AAA", "osd.position")') == "bottom",
          "a screen can move its mini OSD to the bottom edge")
    check(js(f'withOverride({{}}, {sankey}, "osd.position", "left")') == {}, "an unknown OSD edge is refused")
    for corner in ("top-left", "top-right", "bottom-left", "bottom-right"):
        check(js(f'override(withOverride({{}}, {sankey}, "osd.position", "{corner}"), "AAA", "osd.position")') == corner,
              f"the minimal pill can sit in the {corner} corner (OSD 2.0)")
    check(js(f'withOverride({{}}, {sankey}, "osd.position", "middle-right")') == {}, "a Hub anchor is not an OSD corner")
    check(js(f'override(withOverride({{}}, {sankey}, "notifications.popups", false), "AAA", "notifications.popups")') is False,
          "a screen can turn notification popups off (no duplicate on that screen)")
    check(js(f'withOverride({{}}, {sankey}, "notifications.popups", "no")') == {}, "popups take only a boolean")
    check(js(f'override(withOverride({{}}, {sankey}, "transparencyEnabled", true), "AAA", "transparencyEnabled")') is True,
          "a screen can have its own transparency")
    check(js(f'withOverride({{}}, {sankey}, "transparencyEnabled", 1)') == {}, "transparency takes only a boolean")

    check(js(f'override(withOverride({{}}, {sankey}, "wallpaper.list", "folder:mar"), "AAA", "wallpaper.list")') == "folder:mar",
          "a screen can have its own list of wallpapers")
    for value in ('"/home/x"', '"folder:"', "3"):
        check(js(f'withOverride({{}}, {sankey}, "wallpaper.list", {value})') == {}, f"a list is a folder, a label or all of it, not {value}")

    # Hub Next: each screen's own density and shape, from the variant registry.
    for path, value in (("hub.density", "compact"), ("hub.density", "standard"), ("hub.shape", "band"), ("hub.shape", "islands")):
        check(js(f'override(withOverride({{}}, {sankey}, "{path}", "{value}"), "AAA", "{path}")') == value,
              f"a screen can have {path} = {value}")
    for path, value in (("hub.density", '"thin"'), ("hub.density", '"band"'), ("hub.shape", '"compact"'), ("hub.shape", "true")):
        check(js(f'withOverride({{}}, {sankey}, "{path}", {value})') == {}, f"{path} refuses {value}")
    two = f'withOverride(withOverride({{}}, {dell}, "hub.density", "compact"), {sankey}, "hub.density", "standard")'
    check(js(f'[override({two}, keyFor({moved}), "hub.density"), override({two}, "AAA", "hub.density")]') == ["compact", "standard"],
          "two monitors keep different densities, each through a change of port")

    scoped = js("SCOPED")
    rust = (REPO / "cortetsu/desktop-runtime-rs/src/theme_profile.rs").read_text()
    native = re.findall(r'"([\w.]+)"', re.search(r"const SCREEN_PATHS[^=]*= &\[(.*?)\];", rust, re.S).group(1))
    local = re.search(r'const LOCAL_SCREEN_PATH[^=]*= "([\w.]+)"', rust).group(1)
    check(native + [local] == scoped, "the profile validator knows the same per-screen paths, and which one stays home")
    native_overview = re.findall(r'"(\w+)"', re.search(r"const OVERVIEW_KEYS[^=]*= &\[(.*?)\];", rust, re.S).group(1))
    check(sorted(native_overview) == sorted(js("Object.keys(OverviewStyle.DEFAULTS)")),
          "the profile validator knows the same Overview keys")

    print(f"\n{len(failures)} failure(s)")
    return 1 if failures else 0


if __name__ == "__main__":
    sys.exit(main())
