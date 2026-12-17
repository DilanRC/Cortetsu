#!/usr/bin/env python3
"""Gate contract for the typed monitor-local state boundary."""
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
state = (ROOT / "cortetsu/modules/CortetsuScreenState.qml").read_text(encoding="utf-8")
policy = (ROOT / "cortetsu/modules/OverlayPolicy.js").read_text(encoding="utf-8")
content_window = (ROOT / "cortetsu/modules/drawers/ContentWindow.qml").read_text(encoding="utf-8")
FLAGLESS = ("CortetsuHoverSurfaceController.qml", "MiniOsdController.qml", "VariantsController.qml")
controller_paths = sorted((ROOT / "cortetsu/modules").glob("*Controller.qml"))

assert "function setFlag(flag: string, value: bool): bool" in state
assert 'return setRetained(flag, value);' in state
assert 'legacyState[flag] = value;' in state
assert 'typeof state.setFlag === "function"' in policy
assert "setFlag(state, flag, false)" in policy
assert "CortetsuShellState.forScreen(screen)" in content_window
assert "property ScreenState screenState: ShellState.forScreen(screen)" not in content_window
assert "const state = screenState;" in content_window
assert "if (!state)" in content_window
assert "screenState?.cortetsuState?.requiresWindowKeyboardFocus" in content_window
assert "screenState?.launcher" in content_window

# Controllers write through CortetsuOverlayPolicy, whose OverlayPolicy.setFlag
# routes every write through the typed setFlag (asserted above).
for path in controller_paths:
    text = path.read_text(encoding="utf-8")
    assert ".legacyState" not in text, path
    assert "setRetained(" not in text and ".legacyState[" not in text, path
    # These own no surface flag: the hover controller times Bottom Hub popouts,
    # and the mini OSD and variants controllers are IPC entry points that go
    # through CortetsuShellState and CortetsuConfig. The loop above still
    # forbids them the legacy backing object.
    if path.name not in FLAGLESS:
        assert "CortetsuOverlayPolicy.js" in text or "RetainedSurfaceController {" in text, path

print("PASS: controllers consume CortetsuScreenState without leaking the legacy backing object")
