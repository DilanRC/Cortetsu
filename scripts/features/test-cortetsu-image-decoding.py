#!/usr/bin/env python3
"""Images that can be large decode off the GUI thread and at the size drawn.

A synchronous decode blocks the shell's frame; a decode without sourceSize
keeps the full picture (a 4K screenshot for a 40 px thumbnail) in memory.
"""
from pathlib import Path
import re

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"


def image_block(path: str, marker: str) -> str:
    text = (ROOT / path).read_text(encoding="utf-8")
    start = text.index(marker)
    begin = text.rindex("Image {", 0, start)
    return text[begin:start + 600]


clipboard = image_block("modules/clipboard/ClipboardItem.qml", "`file://${root.filePath}`")
assert "asynchronous: true" in clipboard and re.search(r"sourceSize\.width:", clipboard), "clipboard thumbnails are sized"
# The notification picture stays synchronous on purpose: its source may be an
# image://icon URL, and KIconLoader crashes when decoded off the GUI thread
# (test-qml-icon-image-thread.py). It is already bounded by sourceSize 192.
notification = image_block("modules/notifications/Notification.qml", "source: root.showPicture")
assert "asynchronous" not in notification and "sourceSize.width: 192" in notification
wallpaper = image_block("modules/launcher/WallpaperItem.qml", "source: root.modelData.path")
assert "asynchronous: true" in wallpaper and "sourceSize:" in wallpaper, "launcher wallpapers load async"
print("PASS: clipboard and launcher wallpaper images decode asynchronously at their drawn size; notification pictures stay bounded and synchronous")
