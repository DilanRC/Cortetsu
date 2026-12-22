#!/usr/bin/env python3
"""Regression test for the overlay-host focus/exclusivity gap.

The retained-overlay contract (overview, calendar, clipboard, hardware,
displayManager, wallpaperManager) is supposed to close uniformly from three
triggers: fullscreen change, Escape, and HyprlandFocusGrab.onCleared
(click-outside). Before this fix, the ContentWindow adapter patch closed all
six flags on the first two triggers via CortetsuScreenState.closeRetainedOverlays(),
but onCleared only reset `overview` via setRetained("overview", false) --
clicking outside Calendar/Clipboard/Hardware/DisplayManager/WallpaperManager
did not close them.

This test reads the first-party ContentWindow source and asserts it closes
every retained overlay uniformly from all three triggers.
"""
from __future__ import annotations

import re
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
AFTER_BASE_PATCH = '''StyledWindow {
    id: root

    onHasFullscreenChanged: {
        screenState.launcher = false;
        screenState.session = false;
        screenState.dashboard = false;
        screenState.overview = false;
        screenState.calendar = false;
        panels.popouts.close();
    }

    name: "drawers"
    WlrLayershell.exclusionMode: ExclusionMode.Ignore
    WlrLayershell.layer: screenState.overview ? WlrLayer.Overlay : ((fsTransitionProg > 0 && contentItem.Config.general.showOverFullscreen) || (hasSpecialWorkspace && hasFullscreenOnNormalWs) ? WlrLayer.Overlay : WlrLayer.Top)
    WlrLayershell.keyboardFocus: screenState.overview || screenState.calendar || screenState.clipboard || screenState.hardware || screenState.displayManager || screenState.wallpaperManager || screenState.launcher || screenState.session ? WlrKeyboardFocus.OnDemand : WlrKeyboardFocus.None

    mask: (screenState.overview || screenState.calendar) ? null : (hasFullscreen ? emptyRegion : regions)

    anchors.top: true
    anchors.bottom: true

    Shortcut {
        sequence: "Escape"
        enabled: focusGrab.active
        onActivated: {
            root.screenState.launcher = false;
            root.screenState.session = false;
            root.screenState.sidebar = false;
            root.screenState.utilities = false;
            root.screenState.dashboard = false;
            root.screenState.overview = false;
            root.screenState.calendar = false;
            root.screenState.clipboard = false;
            root.screenState.hardware = false;
            root.screenState.displayManager = false;
            root.screenState.wallpaperManager = false;
            panels.popouts.hasCurrent = false;
            bar.closeTray();
        }
    }

    HyprlandFocusGrab {
        id: focusGrab
        active: {
            const s = root.screenState;
            const conf = root.contentItem.Config;
            if (s.overview || s.calendar || s.clipboard || s.hardware || s.displayManager || s.wallpaperManager)
                return true;
            if ((s.launcher && conf.launcher.enabled) || (s.session && conf.session.enabled) || (s.sidebar && conf.sidebar.enabled) || (s.utilities && conf.utilities.enabled))
                return true;
            if (!conf.dashboard.showOnHover && s.dashboard && conf.dashboard.enabled)
                return true;
            return false;
        }
        windows: [root]
        onCleared: {
            root.screenState.launcher = false;
            root.screenState.session = false;
            root.screenState.sidebar = false;
            root.screenState.utilities = false;
            root.screenState.dashboard = false;
            root.screenState.overview = false;
            panels.popouts.hasCurrent = false;
            bar.closeTray();
        }
    }

    StyledRect {
        anchors.fill: parent
        opacity: root.screenState.overview ? CortetsuDesign.scrimOpacity : ((root.screenState.session && Config.session.enabled) || panels.popouts.detachedMode !== "" ? 0.5 : 0)
        color: Colours.palette.m3scrim

        Behavior on opacity {
            NumberAnimation {}
        }
    }
}
'''


def block_between(text: str, start: str, end: str) -> str:
    start_pos = text.find(start)
    assert start_pos >= 0, f"missing block start: {start}"
    end_pos = text.find(end, start_pos)
    assert end_pos >= 0, f"missing block end: {end}"
    return text[start_pos:end_pos]


def main() -> None:
    text = (REPO / "cortetsu/modules/drawers/ContentWindow.qml").read_text(encoding="utf-8")
    regions = (REPO / "cortetsu/modules/drawers/Regions.qml").read_text(encoding="utf-8")

    assert 'import "../bar" as Bar' in text
    assert "Bar.BarWrapper {" in text
    assert "\n        BarWrapper {" not in text
    print("PASS bar-import-boundary")

    fullscreen = block_between(text, "onHasFullscreenChanged: {", "panels.popouts.close();")
    escape = block_between(text, 'sequence: "Escape"', "        }\n    }")
    focus_grab = block_between(text, "readonly property bool wantsFocusGrab: {", "    HyprlandFocusGrab {")
    cleared = block_between(text, "onCleared: {", "bar.closeTray();")

    assert "cortetsuState?.closeRetainedOverlays();" in fullscreen, "onHasFullscreenChanged must close every retained overlay"
    assert "cortetsuState?.closeRetainedOverlays();" in escape, "Escape must close every retained overlay"
    assert "cortetsuState?.closeRetainedOverlays();" in cleared, (
            "FAIL regression: HyprlandFocusGrab.onCleared (click-outside) must close every "
            "retained overlay via closeRetainedOverlays(), matching Escape and fullscreen-change. "
            "Found instead:\n" + cleared
        )
    assert 'setRetained("overview", false)' not in cleared, (
            "FAIL regression: onCleared regressed to partially closing only 'overview' -- "
            "click-outside would no longer close calendar/clipboard/hardware/displayManager/"
            "wallpaperManager overlays"
        )
    print("PASS onCleared-closes-all-retained-overlays")

    assert "screenState?.cortetsuState?.requiresFullInputMask" in text
    assert "screenState?.cortetsuState?.requiresWindowKeyboardFocus" in text
    assert "WlrKeyboardFocus.Exclusive" in text
    assert "if (s.cortetsuState?.retainedOverlayOpen)\n            return false;" in focus_grab, (
        "retained surfaces own their separate overlay input and must not be cleared "
        "by the drawers focus grab"
    )
    # holdsKeyboard covers the Wi-Fi password popout and any popout that asks
    # for the keyboard (bar/popouts/Wrapper.qml).
    assert "if (panels.popouts.isDetached || panels.popouts.holdsKeyboard)" in focus_grab
    popouts = (REPO / "cortetsu/modules/bar/popouts/Wrapper.qml").read_text(encoding="utf-8")
    assert 'currentName === "wirelesspassword"' in popouts.split("readonly property bool holdsKeyboard", 1)[1].split("\n", 1)[0]
    assert "active: root.wantsFocusGrab" in text
    # O-3: while the grab is wanted the window stays OnDemand, so it never
    # switches to `none` under a live grab (Hyprland then clears the grab).
    keyboard = block_between(text, "readonly property int keyboardFocusMode:", "readonly property string keyboardFocusPolicyName")
    assert "WlrLayershell.keyboardFocus: keyboardFocusMode" in text
    assert "wantsFocusGrab" in keyboard and "WlrKeyboardFocus.OnDemand" in keyboard, keyboard
    assert "\n    focusable:" not in text, "a second binding would write the same keyboard mode"
    assert "root.screenState?.cortetsuState?.overview ? CortetsuDesign.scrimOpacity" in text
    print("PASS input-mask-focus-scrim-still-wired")

    # R-02: the hub is a separate Top layer. Outside the grab, a press on the
    # bell clears the grab and the bell then reopens the sidebar.
    grab = block_between(text, "    HyprlandFocusGrab {", "        onCleared:")
    assert "windows: [root, root.screenState?.cortetsuState?.bottomHub]" in grab, grab
    print("PASS focus-grab-includes-bottom-hub")

    # Panels can be null while the QML graph starts or shuts down. Regions
    # must then subtract an empty geometry instead of dereferencing a null
    # alias and leaving the input mask in an invalid state.
    # The incremental collector of Qt 6.12.1 frees properties of live objects:
    # popouts stop opening (QTBUG-152364, docs/evidence/qt-gc-incremental).
    assert "//@ pragma DefaultEnv QV4_GC_TIMELIMIT=0" in (REPO / "cortetsu/shell.qml").read_text(encoding="utf-8")
    # The holes declare no property: Qt can lose the storage of a declared one
    # while the object lives, and the hole then lets clicks through.
    holes = regions[regions.index("    Region {"):]
    assert holes.count("    Region {") == 7 and holes.count("Intersection.Subtract") == 7
    assert not re.search(r"\bproperty\b", re.sub(r"//.*", "", holes)), "a hole declares a property"
    panels = re.findall(r"root\.panels\.\w+(\??\.)", holes)
    assert panels and set(panels) == {"?."}, "a panel is read without a null guard"
    print("PASS drawer-regions-null-safe")

    assert "property Item panel: null" in text
    for expression in ("panel?.visible ?? false", "panel?.x ?? 0", "panel?.width ?? 0"):
        assert expression in text, expression
    print("PASS drawer-panel-background-null-safe")

    print("ContentWindow focus-grab parity tests: OK")


if __name__ == "__main__":
    main()
