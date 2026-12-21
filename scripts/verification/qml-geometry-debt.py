#!/usr/bin/env python3
"""Geometry debt of the shell QML (QML Next Generation, phase 1 → phase 2).

Complements qml-design-lint.py, which covers colour, radius, duration and
motion literals but not sizes, margins or spacing (font sizes are left out). This counts, per property and per
module, the geometry bindings that are a bare number instead of a
CortetsuDesign token. 0, 1 and -1 are not counted (hairlines, resets).

Only one binding per line, at its start: `Item { width: 24; height: 24 }`
and expressions like `24 * 2` are not counted, so the figure is a floor.
Two kinds of literal are right as they are and are reported apart, not as debt:
files that import WeTheme.js (Orbital's copy of Wallpaper Engine, measured from
its window) and ornamental insets (negative, or up to 3 px: accent bars,
shadows, corner badges).

It is a progress metric (a gate only for modules/lock, in the lock variants test): some literals are right (an icon glyph
box, a one-pixel rule). Phase 2 tracks the share going down.

    qml-geometry-debt.py [--json]
"""
import argparse
import collections
import json
import re
from pathlib import Path

QML_ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
# Same exclusions as qml-design-lint.py: tokens, tests and fixtures may hold literals.
SKIP_DIRS = ("theme", "tests", "fixtures")
BLOCK_COMMENT = re.compile(r"/\*.*?\*/", re.S)
PROPERTY = re.compile(
    r"^\s*(?:anchors\.)?(spacing|margins?|(?:left|right|top|bottom)Margin|"
    r"(?:left|right|top|bottom)?[pP]adding|implicitWidth|implicitHeight|width|height|"
    r"Layout\.(?:preferred|minimum|maximum)(?:Width|Height))"
    r"\s*:\s*(.+?)\s*;?\s*(?://.*)?$")
NUMBER = re.compile(r"^-?\d+(?:\.\d+)?$")
MEASURED_COPY = re.compile(r'^import\s+"[^"]*WeTheme\.js"', re.M)


def ornamental(name, value):
    return name.lower().endswith(("margin", "margins")) and float(value) <= 3


def scan(root=QML_ROOT):
    by_property, by_module, files = collections.Counter(), collections.Counter(), set()
    tokens = measured = ornaments = 0
    for path in sorted(root.rglob("*.qml")):
        relative = path.relative_to(root)
        if any(part in SKIP_DIRS for part in relative.parts[:-1]):
            continue
        module = "/".join(relative.parts[:2]) if len(relative.parts) > 2 else relative.parts[0]
        try:
            text = path.read_text(encoding="utf-8")
        except (OSError, UnicodeDecodeError):
            continue
        # Blank block comments, keeping line breaks.
        text = BLOCK_COMMENT.sub(lambda m: "\n" * m.group().count("\n"), text)
        copy = bool(MEASURED_COPY.search(text))
        for line in text.splitlines():
            match = PROPERTY.match(line)
            if not match:
                continue
            value = match.group(2)
            if NUMBER.match(value) and value not in ("0", "1", "-1"):
                if copy:
                    measured += 1
                    continue
                if ornamental(match.group(1), value):
                    ornaments += 1
                    continue
                by_property[match.group(1)] += 1
                by_module[module] += 1
                files.add(relative)
            elif "CortetsuDesign" in value:
                tokens += 1
    literals = sum(by_property.values())
    return {
        "literals": literals,
        "files": len(files),
        "token_bindings": tokens,
        "measured_copy": measured,
        "ornamental": ornaments,
        "literal_share": round(literals / (literals + tokens), 3) if literals + tokens else 0.0,
        "by_property": dict(by_property.most_common()),
        "by_module": dict(by_module.most_common()),
    }


def main():
    parser = argparse.ArgumentParser(description=__doc__.splitlines()[0])
    parser.add_argument("--json", action="store_true")
    args = parser.parse_args()
    report = scan()
    if args.json:
        print(json.dumps(report, indent=1, ensure_ascii=False))
        return
    print(f"{report['literals']} geometry literals in {report['files']} files; "
          f"{report['token_bindings']} token bindings ({report['literal_share']:.0%} literal)")
    print(f"apart: {report['measured_copy']} in the Wallpaper Engine copy, {report['ornamental']} ornamental insets")
    for module, count in list(report["by_module"].items())[:10]:
        print(f"  {count:4d}  {module}")


if __name__ == "__main__":
    main()
