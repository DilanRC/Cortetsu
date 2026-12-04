#!/usr/bin/env python3
"""Regression gate for the KIconLoader startup crash (SIGSEGV in
KIconLoader::loadScaledIcon, fixed in f880c81b).

`image://icon` is served by qtengine's KIconLoader, which is not thread-safe.
An Image with `asynchronous: true` decodes on Qt's pixmap reader thread, so any
such Image whose source can be an icon-theme lookup races the GUI thread and
crashes the shell at random. This scans every QML file in the shell, not a
fixed list, so a new surface cannot reintroduce the race unnoticed.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
IMAGE_OPEN = re.compile(r"\b(?:Image|IconImage|AnimatedImage)\s*\{")
# Expressions that resolve to the icon image provider.
ICON_SOURCE = re.compile(r"iconPath\(|image://icon|getAppIcon\(|\.icon\b|\bicon\s*[:\)]")


def blocks(text: str):
    for match in IMAGE_OPEN.finditer(text):
        depth, i = 0, match.end() - 1
        while i < len(text):
            if text[i] == "{":
                depth += 1
            elif text[i] == "}":
                depth -= 1
                if depth == 0:
                    break
            i += 1
        yield match.start(), text[match.start() : i + 1]


def offenders(root: Path) -> list[str]:
    found = []
    for path in sorted((root / "cortetsu").rglob("*.qml")):
        text = path.read_text(encoding="utf-8")
        for start, block in blocks(text):
            if not re.search(r"asynchronous:\s*true", block):
                continue
            source = "\n".join(l for l in block.splitlines() if re.match(r"\s*source\s*:", l) or "iconPath" in l)
            if ICON_SOURCE.search(source):
                line = text.count("\n", 0, start) + 1
                found.append(f"{path.relative_to(root)}:{line}")
    return found


def self_test() -> None:
    bad = 'Image {\n  asynchronous: true\n  source: Quickshell.iconPath(x.icon, true)\n}'
    good = 'Image {\n  asynchronous: false\n  source: Quickshell.iconPath(x.icon, true)\n}'
    photo = 'Image {\n  asynchronous: true\n  source: "file://" + path\n}'
    for text, expected in ((bad, 1), (good, 0), (photo, 0)):
        hits = [b for _, b in blocks(text) if re.search(r"asynchronous:\s*true", b) and ICON_SOURCE.search(b.split("source")[1])]
        assert len(hits) == expected, (text, hits)


if __name__ == "__main__":
    self_test()
    bad = offenders(ROOT)
    # Indirect sources the scan cannot follow (an icon path passed in as a
    # plain property by the caller).
    for rel in ("cortetsu/modules/keyboards/SelectableRow.qml",):
        if re.search(r"asynchronous:\s*true", (ROOT / rel).read_text(encoding="utf-8")):
            bad.append(f"{rel} (receives Quickshell.iconPath from keyboards/Content.qml)")
    if bad:
        print("async Image loading image://icon (KIconLoader is not thread-safe):")
        print("\n".join(f"  {b}" for b in bad))
        sys.exit(1)
    print("PASS no asynchronous image://icon loads")
