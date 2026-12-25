#!/usr/bin/env python3
"""Every icon written in the shell exists in the three icon families.

A name the font lacks is painted as a word. Qt measures each literal name in
Rounded, Sharp and Outlined: a glyph is about one square wide, a word is not.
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
# `icon` in these is a desktop icon or an identifier of its own, not a glyph.
OTHER = {"kitty", "firefox"}
PROBE = """
import QtQuick
import QtQuick.Window
Window {
    visible: true; width: 10; height: 10
    TextMetrics { id: metrics }
    Component.onCompleted: {
        const names = %s, bad = [];
        for (const family of ["Material Symbols Rounded", "Material Symbols Sharp", "Material Symbols Outlined"]) {
            metrics.font = Qt.font({ family: family, pixelSize: 24 });
            metrics.text = "not_an_icon_name";
            if (metrics.advanceWidth < 60) bad.push(family + ": the probe cannot tell a word from an icon");
            for (const name of names) {
                metrics.text = name;
                if (metrics.advanceWidth > 40) bad.push(family + ": " + name);
            }
        }
        console.log("ICONS " + JSON.stringify(bad));
        Qt.quit();
    }
}
"""

used: dict[str, str] = {}
listing = subprocess.run(["git", "ls-files", "-co", "--exclude-standard", "cortetsu/*.qml", "cortetsu/*.js"],
                         cwd=REPO, capture_output=True, text=True, check=True).stdout.split()
for name in listing:
    if "/tests/" in name or not (REPO / name).is_file():
        continue
    text = (REPO / name).read_text(encoding="utf-8")
    for match in (*PROPERTY.finditer(text), *ICON.finditer(text)):
        used.setdefault(match.group(1), f"{name}:{text[:match.start()].count(chr(10)) + 1}")
names = sorted(set(used) - OTHER)
assert len(names) > 150, f"only {len(names)} icon names found: the search is broken"
with tempfile.TemporaryDirectory(prefix="cortetsu-icons-") as temporary:
    probe = Path(temporary) / "probe.qml"
    probe.write_text(PROBE % json.dumps(names), encoding="utf-8")
    result = subprocess.run(["/usr/lib/qt6/bin/qml", str(probe)], capture_output=True, text=True, timeout=60,
                            env={**os.environ, "QT_QPA_PLATFORM": "offscreen", "QT_LOGGING_RULES": "", "QT_FORCE_STDERR_LOGGING": "1"})
found = re.search(r"ICONS (\[.*\])", result.stdout + result.stderr)
assert found, result.stdout + result.stderr
bad = json.loads(found.group(1))
assert not bad, "\n".join(f"{entry} ({used.get(entry.split(': ')[-1], '')})" for entry in bad)
print(f"PASS: {len(names)} icon names exist in Rounded, Sharp and Outlined")
