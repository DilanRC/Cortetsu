#!/usr/bin/env python3
"""Every icon written in the shell exists in the three icon families, and Cortetsu draws it.

A name the font lacks is painted as a word. Qt measures each literal name in
Rounded, Sharp and Outlined: a glyph is about one square wide, a word is not.
A name without a drawing would leave the theme's own hand for Material Symbols.
"""
import json
import os
import re
import subprocess
import tempfile
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
PROPERTY = re.compile(r'\b(?:icon|iconName|glyph|actionIcon|trailingIcon)\s*:\s*"([a-z][a-z0-9_]*)"')
ICON = re.compile(r'\b(?:CortetsuIcon|WeIcon)\s*\{[^{}]*?\btext:\s*"([a-z][a-z0-9_]*)"')
RUST = re.compile(r'"icon"\s*:\s*"([a-z][a-z0-9_]*)"')
# Any other string that happens to be the name of a Material Symbol. One that is
# a mode, a key or an id and never an icon goes in WORDS.
LITERAL = re.compile(r'"([a-z][a-z0-9_]+)"')
WORDS = set("""accessibility automation browse cached call capture cards comment commit create details dropdown enable
    explicit feedback files filter gif grain hardware label launch light lists lyrics maximize minimize mode move navigation news
    odt output package pages password phone pinch poll privacy radio scale scan scene select sleep source stack start step sweep switch
    transform watch anchor face schema""".split())
# Names put together at run time: utils/Icons.qml.
LEVELS = ([f"battery_{n}_bar" for n in range(7)] + [f"battery_charging_{n}" for n in (30, 50, 60, 80, 90, "full")] + ["battery_full", "signal_wifi_0_bar"]
          + [f"network_wifi{bars}{lock}" for bars in ("", "_1_bar", "_2_bar", "_3_bar") for lock in ("", "_locked")])
# `icon` in these is a desktop icon or an identifier of its own, not a glyph.
OTHER = {"kitty", "firefox"}
PROBE = """
import QtQuick
import QtQuick.Window
Window {
    visible: true; width: 10; height: 10
    TextMetrics { id: metrics }
    Component.onCompleted: {
        const names = %s, maybe = %s, bad = [], glyphs = [];
        for (const family of ["Material Symbols Rounded", "Material Symbols Sharp", "Material Symbols Outlined"]) {
            metrics.font = Qt.font({ family: family, pixelSize: 24 });
            metrics.text = "not_an_icon_name";
            if (metrics.advanceWidth < 60) bad.push(family + ": the probe cannot tell a word from an icon");
            for (const name of names) {
                metrics.text = name;
                if (metrics.advanceWidth > 40) bad.push(family + ": " + name);
            }
        }
        for (const name of maybe) {
            metrics.text = name;
            if (metrics.advanceWidth <= 40) glyphs.push(name);
        }
        console.log("ICONS " + JSON.stringify({ bad: bad, glyphs: glyphs }));
        Qt.quit();
    }
}
"""

used: dict[str, str] = {}
maybe: dict[str, str] = {}
listing = subprocess.run(["git", "ls-files", "-co", "--exclude-standard", "cortetsu/*.qml", "cortetsu/*.js", "cortetsu/*.rs"],
                         cwd=REPO, capture_output=True, text=True, check=True).stdout.split()
for name in listing:
    if "/tests/" in name or not (REPO / name).is_file():
        continue
    text = (REPO / name).read_text(encoding="utf-8")
    if name.endswith(".rs"):
        for match in RUST.finditer(text):
            used.setdefault(match.group(1), name)
        continue
    for match in (*PROPERTY.finditer(text), *ICON.finditer(text)):
        used.setdefault(match.group(1), f"{name}:{text[:match.start()].count(chr(10)) + 1}")
    for match in LITERAL.finditer(text):
        maybe.setdefault(match.group(1), f"{name}:{text[:match.start()].count(chr(10)) + 1}")
used.update({name: "cortetsu/utils/Icons.qml" for name in LEVELS})
names = sorted(set(used) - OTHER)
assert len(names) > 150, f"only {len(names)} icon names found: the search is broken"
with tempfile.TemporaryDirectory(prefix="cortetsu-icons-") as temporary:
    probe = Path(temporary) / "probe.qml"
    probe.write_text(PROBE % (json.dumps(names), json.dumps(sorted(maybe))), encoding="utf-8")
    result = subprocess.run(["/usr/lib/qt6/bin/qml", str(probe)], capture_output=True, text=True, timeout=60,
                            env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_LOGGING_RULES": "", "QT_FORCE_STDERR_LOGGING": "1"})
found = re.search(r"ICONS (\{.*\})", result.stdout + result.stderr)
assert found, result.stdout + result.stderr
report = json.loads(found.group(1))
bad = report["bad"]
assert not bad, "\n".join(f"{entry} ({used.get(entry.split(': ')[-1], '')})" for entry in bad)
drawn = set(json.loads(re.search(r"\{.*\}|\[.*\]", (REPO / "cortetsu/theme/IconGlyphs.js").read_text(encoding="utf-8")).group()))
missing = sorted((set(names) | (set(report["glyphs"]) - WORDS)) - drawn - OTHER)
assert not missing, "draw them in scripts/assets/icon_skeletons.py:\n" + "\n".join(f"{name} ({used.get(name) or maybe[name]})" for name in missing)
print(f"PASS: {len(names)} icon names exist in Rounded, Sharp and Outlined, and Cortetsu draws every one")
