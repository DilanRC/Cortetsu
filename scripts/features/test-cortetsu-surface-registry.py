#!/usr/bin/env python3
"""F1a gate: one canonical surface registry and no parallel flag lists.

The QML engine checks the behaviour in cortetsu/tests/qml/surfaces. This gate
checks what QML cannot see about itself: that the property declarations match
the registry and that no policy file keeps its own copy of a flag list.
"""
from __future__ import annotations

import re
import sys
from pathlib import Path

sys.path.insert(0, str(Path(__file__).resolve().parent))
import surface_registry as registry  # noqa: E402

ROOT = registry.ROOT
MODULES = ROOT / "cortetsu/modules"


def read(relative: str) -> str:
    return (ROOT / relative).read_text(encoding="utf-8")


surfaces = registry.load()["surfaces"]
names = registry.group("names")
retained = registry.group("retained")

# 1. The table itself: unique names, known kinds, groups derived from it.
assert len(names) == len(set(names)) == len(surfaces) == 18, names
assert {entry["kind"] for entry in surfaces} == {"retained", "transient", "chrome"}
base_fields = {"name", "kind", "exclusive", "ownsKeyboard", "fullscreenGuard"}
for entry in surfaces:
    assert set(entry) - base_fields <= {"previewable", "pinnable", "window"} and base_fields <= set(entry), entry
    assert "pinnable" not in entry or (entry["pinnable"] is True and entry["kind"] == "retained"), entry
    if "previewable" in entry:
        assert entry["previewable"] is True, entry
    if entry["kind"] == "retained":
        assert entry["exclusive"] and not entry["fullscreenGuard"], entry
        assert entry["ownsKeyboard"] != entry.get("window", False), entry
    if entry["kind"] == "chrome":
        assert not (entry["exclusive"] or entry["ownsKeyboard"] or entry["fullscreenGuard"]), entry
    # Every shortcut-driven panel is guarded the same way by its shortcut and by IPC.
    if entry["kind"] == "transient":
        assert entry["fullscreenGuard"], entry
assert {entry["name"] for entry in surfaces if entry.get("previewable")} == {"launcher", "session", "dashboard"}
# Parity with F0: OSD coexists, the bar is never part of the policy.
osd = next(entry for entry in surfaces if entry["name"] == "osd")
assert osd["kind"] == "transient" and not osd["exclusive"], osd
# The windows of the desktop: another surface does not close them, they take no
# keyboard of the shell's own, and each one has its host.
windows = registry.group("windows")
assert set(windows) == {"settings", "wallpaperManager", "hardware", "center", "keyboards", "cheatsheet"}, windows
assert registry.group("yielding") == [n for n in registry.group("exclusive") if n not in windows]
assert registry.group("overlays") == [n for n in retained if n not in windows]
assert registry.group("pinnable") == ["claude"], "only Claude can be pinned"
window_host = read("cortetsu/modules/SurfaceWindowsHost.qml")
hosted = set(re.findall(r"^        (\w+): \{ title:", window_host, re.M))
assert hosted == set(windows) - {"settings"} | set(registry.group("pinnable")), hosted
overlay_host = read("cortetsu/modules/RetainedSurfacesHost.qml")
for name in re.findall(r'^import "(\w+)" as', window_host, re.M):
    assert f'import "{name}"' not in overlay_host, f"{name} is hosted twice"

# 2. Declarations that QML forces us to spell out must match the table.
screen_state = read("cortetsu/components/ScreenState.qml")
typed_state = read("cortetsu/modules/CortetsuScreenState.qml")
assert sorted(registry.declared_bools(screen_state)) == sorted(names), registry.declared_bools(screen_state)
assert not registry.declared_bools(screen_state, readonly=True), "ScreenState must not derive input flags"
typed_flags = [flag for flag in registry.declared_bools(typed_state, readonly=True)
               if not flag.startswith(("retainedOverlayOpen", "requires"))]
assert sorted(typed_flags) == sorted(retained), typed_flags
for flag in retained:
    assert f"readonly property bool {flag}: !!legacyState.{flag}" in typed_state, flag
for derived in ("retainedOverlayOpen", "requiresOverlayLayer", "requiresFullInputMask", "requiresWindowKeyboardFocus"):
    assert f"readonly property bool {derived}:" in typed_state, derived

# 3. Every consumer of the classification imports the registry and keeps no
#    literal list of surface names (two or more names inside one [...]).
consumers = {
    "cortetsu/modules/OverlayPolicy.js": '.import "SurfaceRegistry.js" as Surfaces',
    "cortetsu/modules/CortetsuOverlayPolicy.js": '.import "SurfaceRegistry.js" as Surfaces',
    "cortetsu/modules/CortetsuScreenState.qml": 'import "SurfaceRegistry.js" as Surfaces',
    "cortetsu/components/ScreenState.qml": 'import "../modules/SurfaceRegistry.js" as Surfaces',
    "cortetsu/modules/Shortcuts.qml": 'import "SurfaceRegistry.js" as Surfaces',
}
name_pattern = "|".join(re.escape(name) for name in names)
literal_list = re.compile(rf'\[[^\]\[]*"(?:{name_pattern})"[^\]\[]*"(?:{name_pattern})"[^\]\[]*\]')
for relative, marker in consumers.items():
    text = read(relative)
    assert marker in text, f"{relative} must import the registry"
    found = literal_list.findall(text)
    assert not found, f"{relative} keeps a parallel surface list: {found}"
    if relative == "cortetsu/modules/CortetsuScreenState.qml":
        previewable = set(registry.group("previewable"))
        synchronized_handlers = {
            handler[0].lower() + handler[1:]
            for handler in re.findall(r"function on([A-Z][A-Za-z0-9]*)Changed\(", text)
        }
        synchronized_causes = re.findall(r'setOpenCause\("([A-Za-z]+)", "closed"\)', text)
        assert synchronized_handlers == previewable, synchronized_handlers
        assert sorted(synchronized_causes) == sorted(previewable), synchronized_causes
    elif relative.endswith((".js", "ScreenState.qml")):
        for flag in names:
            assert f'"{flag}"' not in text, f"{relative} spells {flag} itself"

# The same scan over every first-party module: a new hard-coded list of
# surfaces anywhere else must be either derived from the registry or listed
# here with the reason it is not a surface classification.
allowed = {
    # Drawer drag thresholds read per-panel config groups, not open state.
    ("cortetsu/modules/drawers/ContentWindow.qml", '["dashboard", "launcher", "session", "sidebar"]'),
    # Config migration of the launcher/sidebar sections.
    ("cortetsu/modules/CortetsuConfig.qml", '["launcher", "sidebar"]'),
    # This is a candidate list of live window hosts for keyboard ownership,
    # not another inventory of open surface flags.
    ("cortetsu/modules/ShellLifecycle.qml", """[
                    { surface: "drawers", window: typed?.drawerWindow,
                        policy: typed?.drawerWindow?.keyboardFocusPolicyName ?? "none" },
                    { surface: "launcher", window: typed?.launcherWindow,
                        policy: typed?.launcherWindow?.keyboardFocusPolicyName ?? "none" },
                    { surface: "dashboard", window: typed?.dashboardWindow,
                        policy: typed?.dashboardWindow?.keyboardFocusPolicyName ?? "none" },
                    { surface: "session", window: typed?.sessionWindow,
                        policy: typed?.sessionWindow?.keyboardFocusPolicyName ?? "none" },
                    { surface: "retained_surfaces", window: typed?.retainedSurfacesWindow,
                        policy: typed?.retainedSurfacesWindow?.keyboardFocusPolicyName ?? "none" },
                    { surface: "bottom_hub", window: typed?.bottomHub,
                        policy: typed?.bottomHub?.keyboardFocusPolicyName ?? "none" }
                ]"""),
}
for path in sorted(list(MODULES.rglob("*.qml")) + list(MODULES.rglob("*.js")) + list((ROOT / "cortetsu/components").rglob("*.qml"))):
    relative = path.relative_to(ROOT).as_posix()
    if relative == "cortetsu/modules/SurfaceRegistry.js" or "/tests/" in relative:
        continue
    for match in literal_list.findall(path.read_text(encoding="utf-8")):
        assert (relative, match) in allowed, f"{relative}: surface list outside the registry: {match}"

# 4. One transition path: every open goes through CortetsuOverlayPolicy, so no
#    module writes a surface flag to true itself (closing writes stay local).
policy_users = (
    "cortetsu/modules/RetainedSurfaceController.qml", "cortetsu/modules/OverviewController.qml",
    "cortetsu/modules/Shortcuts.qml", "cortetsu/modules/BottomHub.qml",
    "cortetsu/modules/settings/SettingsContext.qml", "cortetsu/modules/dashboard/Today.qml",
)
for relative in policy_users:
    assert "CortetsuOverlayPolicy.js\" as OverlayPolicy" in read(relative), f"{relative} must use the policy"
direct_open = re.compile(r"(?:setRetained|setFlag)\([^)]*,\s*true\)|\.(?:" + name_pattern + r")\s*=\s*(?:true|!)")
allowed_direct = {
    # Pointer peeks of the legacy drawer (hover at a screen edge, drag). A
    # retained surface on the same screen takes the full input mask, so these
    # cannot stack over it; a peek on another screen is not an explicit
    # request and must not close what is open there (F1a O-4).
    "cortetsu/modules/drawers/Interactions.qml",
}
for path in sorted(list(MODULES.rglob("*.qml")) + list(MODULES.rglob("*.js"))):
    relative = path.relative_to(ROOT).as_posix()
    if "/tests/" in relative or relative in allowed_direct or relative.endswith(("CortetsuOverlayPolicy.js", "CortetsuScreenState.qml")):
        continue
    found = direct_open.findall(path.read_text(encoding="utf-8"))
    assert not found, f"{relative} opens a surface around CortetsuOverlayPolicy: {found}"
for controller in ("Calendar", "Clipboard", "Display", "Hardware", "Keyboards", "Wallpaper"):
    assert "RetainedSurfaceController {" in read(f"cortetsu/modules/{controller}Controller.qml"), controller

# 5. The registry ships in every generation. The QML behavior suite runs in the
#    generation builder and repository test gate; this source gate runs in the
#    repository test command.
build = read("cortetsu/bin/build-runtime.sh")
cli = read("scripts/cortetsu")
assert "modules/SurfaceRegistry.js" in build
assert "modules/CortetsuShellInspect.js" in build
assert "modules/ShellLifecycle.qml" in build
assert 'for suite in hardware hypr surfaces calendar pomodoro' in build
assert 'timeout 300 "$qml_runner" -input "$REPO/cortetsu/tests/qml/$suite"' in build
assert 'for directory in focus components hardware hypr keyboards settings surfaces calendar pomodoro bottomhub' in cli
assert 'run_qml_test "cortetsu/tests/qml/$directory"' in cli
# The installed CLI is interpreter-free (build-native.sh rejects python3);
# this check runs from the build regressions instead.
assert "python3" not in cli
assert "scripts/features/test-cortetsu-surface-registry.py" in read("scripts/verification/build-regressions.sh")

print(f"PASS: {len(names)} surfaces in one registry ({len(retained)} retained); no parallel lists in {len(consumers)} consumers")
