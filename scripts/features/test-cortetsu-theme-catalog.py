#!/usr/bin/env python3
"""The offered themes: one list, readable terminals and no two alike.

qml-design-lint.py holds the contrast of every profile's own tokens. This holds
what a catalogue adds: that nobody keeps a second list, that a terminal can be
read in each theme, that the themes differ in more than colour, and that their
fonts come from a package Cortetsu declares.
"""
import json
import math
import re
import subprocess
import sys
import tomllib
from itertools import combinations
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
TEMPLATES = REPO / "cortetsu/platform-rs/templates"
CATALOG = json.loads((TEMPLATES / "theme-catalog.json").read_text())
PROFILES = json.loads((TEMPLATES / "theme-profiles.json").read_text())
PALETTES = json.loads((REPO / "cortetsu/theme/ThemePalettes.json").read_text())
IDS = [theme["id"] for theme in CATALOG]
# Which package carries each family a theme may name.
PACKAGES = {"Rubik": "ttf-rubik-vf", "Adwaita Sans": "adwaita-fonts", "Adwaita Mono": "adwaita-fonts",
            "Cantarell": "cantarell-fonts", "Noto Sans": "noto-fonts", "Noto Serif": "noto-fonts",
            "Noto Serif Display": "noto-fonts", "Material Symbols Rounded": "ttf-material-symbols-variable",
            "Material Symbols Sharp": "ttf-material-symbols-variable",
            "Material Symbols Outlined": "ttf-material-symbols-variable"}


def defaults() -> dict:
    text = (REPO / "cortetsu/theme/CortetsuDesignDefaults.js").read_text()
    values = {name: json.loads(value) for name, value in
              re.findall(r'^var (\w+) = ("[^"\n]*"|-?[0-9.]+)$', text, re.M)}
    for alias, name in re.findall(r"^var (\w+) = ([a-z]\w+)$", text, re.M):
        values[alias] = values.get(name)
    return values


def channels(colour: str) -> list[float]:
    values = [int(colour.lstrip("#")[k:k + 2], 16) / 255 for k in (0, 2, 4)]
    return [v / 12.92 if v <= 0.04045 else ((v + 0.055) / 1.055) ** 2.4 for v in values]


def contrast(a: str, b: str) -> float:
    la, lb = (sum(w * c for w, c in zip((0.2126, 0.7152, 0.0722), channels(x))) for x in (a, b))
    return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)


def oklab(colour: str) -> tuple[float, float, float]:
    r, g, b = channels(colour)
    l, m, s = (math.cbrt(v) for v in (0.4122214708 * r + 0.5363325363 * g + 0.0514459929 * b,
                                      0.2119034982 * r + 0.6806995451 * g + 0.1073969566 * b,
                                      0.0883024619 * r + 0.2817188376 * g + 0.6299787005 * b))
    return (0.2104542553 * l + 0.7936177850 * m - 0.0040720468 * s,
            1.9779984951 * l - 2.4285922050 * m + 0.4505937099 * s,
            0.0259040371 * l + 0.7827717662 * m - 0.8086757660 * s)


def hue_gap(a: str, b: str) -> float:
    ha, hb = (math.degrees(math.atan2(lab[2], lab[1])) for lab in (oklab(a), oklab(b)))
    return abs((ha - hb + 180) % 360 - 180)


assert len(IDS) >= 15 and len(set(IDS)) == len(IDS), IDS
assert set(IDS) == set(PROFILES) == set(PALETTES), "catalogue, profiles and palettes name the same themes"

# One list. A quoted theme name in the source is the start of a second one, or
# a rule for one theme that belongs in its tokens. "ink" is the default and
# "washi" also a colour of the palette, so those two count only side by side.
named = "|".join(id for id in IDS if id not in ("ink", "washi"))
listed = re.compile(rf"""["'`]({named})["'`]|["'`]ink["'`]\W{{1,40}}["'`]washi["'`]""", re.I)
sources = subprocess.run(["git", "ls-files", "cortetsu/*.qml", "cortetsu/*.js", "cortetsu/*.rs", "cortetsu/bin/*"],
                         cwd=REPO, capture_output=True, text=True, check=True).stdout.split()
copies = [name for name in sources if "/tests/" not in name and "/theme/" not in name and (REPO / name).is_file()
          and listed.search((REPO / name).read_text(errors="replace"))]
assert not copies, f"a hand-written list of themes: use ThemeProfiles.js or theme_sync::known ({copies})"

base = defaults()
themes = {name: {**base, **PROFILES[name]} for name in IDS}
for name, tokens in themes.items():
    palette = PALETTES[name]
    for n in (*range(1, 7), *range(9, 15)):
        for ground in ("background", "surface"):
            ratio = contrast(palette[f"term{n}"], palette[ground])
            assert ratio >= 4.5, f"{name}: term{n} on {ground} is {ratio:.2f}:1"
    # Vermillion means danger: an accent of its hue would say it everywhere.
    gap = hue_gap(tokens["colorPrimary"], tokens["colorVermillion"])
    assert gap >= 18, f"{name}: the accent is {gap:.0f} degrees from vermillion"
    for token in ("fontUi", "fontHeading", "fontInk", "fontIcon"):
        assert tokens[token] in PACKAGES, f"{name}: {token} names {tokens[token]}, which no declared package carries"

declared = {package for group in tomllib.loads((REPO / "packages/arch.toml").read_text())["group"].values()
            for package in group["packages"]}
assert set(PACKAGES.values()) <= declared, set(PACKAGES.values()) - declared

# Two themes are two when a glance tells them apart: by material, or by colour.
for a, b in combinations(IDS, 2):
    if themes[a]["materialStyle"] != themes[b]["materialStyle"]:
        continue
    apart = sum(math.dist(oklab(themes[a][k]), oklab(themes[b][k])) for k in ("colorPrimary", "colorSurface"))
    assert apart >= 0.08, f"{a} and {b} share a material and look alike ({apart:.3f})"
shapes = {}
for name, tokens in themes.items():
    key = tuple(tokens[k] for k in ("materialStyle", "fontHeading", "fontUi", "radiusSurface", "rowHeight", "fontIcon", "iconWeight"))
    assert tokens["iconHand"] == name, f"{name} draws its icons with the hand of {tokens['iconHand']}"
    assert key not in shapes, f"{name} is {shapes[key]} in other colours"
    shapes[key] = name

# One font per theme, from the drawings that are here, and nothing by hand.
subprocess.run([sys.executable, "scripts/assets/build-icon-fonts.py", "--check"], cwd=REPO, check=True)
fonts = {path.stem: path for path in (REPO / "cortetsu/assets/icons").iterdir()}
assert set(fonts) == set(IDS), set(fonts) ^ set(IDS)
assert len({path.read_bytes() for path in fonts.values()}) == len(IDS), "two themes ship the same icon font"

high = themes["shirokuro"]
worst = min(contrast(high[fg], high[bg]) for fg in ("colorOnSurface", "colorOnSurfaceVariant", "colorVermillion", "colorOutline")
            for bg in ("colorSumi", "colorTetsu", "colorSurfaceHigh"))
assert worst >= 6.95, f"Shirokuro promises 7:1 and gives {worst:.2f}:1"
print(f"PASS: {len(IDS)} themes from one list, terminals at 4.5:1 or more, none repeated")
