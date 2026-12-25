from pathlib import Path

repo = Path(__file__).resolve().parents[2]
toaster = (repo / "cortetsu/services/CortetsuToaster.qml").read_text(encoding="utf-8")
view = (repo / "cortetsu/modules/utilities/toasts/Toasts.qml").read_text(encoding="utf-8")
item = (repo / "cortetsu/modules/utilities/toasts/ToastItem.qml").read_text(encoding="utf-8")
bottom_hub = (repo / "cortetsu/modules/BottomHub.qml").read_text(encoding="utf-8")
pomodoro = (repo / "cortetsu/modules/pomodoro/Pomodoro.qml").read_text(encoding="utf-8")
panels = (repo / "cortetsu/modules/drawers/Panels.qml").read_text(encoding="utf-8")
hub = (repo / "cortetsu/modules/BottomHub.qml").read_text(encoding="utf-8")
hypr = (repo / "cortetsu/modules/CortetsuHypr.qml").read_text(encoding="utf-8")
notifs = (repo / "cortetsu/services/Notifs.qml").read_text(encoding="utf-8")
players = (repo / "cortetsu/services/Players.qml").read_text(encoding="utf-8")

for source in (toaster, view, item, panels, hub):
    for legacy in ("Caelestia", "GlobalConfig", "qs.services", "qs.components"):
        assert legacy not in source, legacy

assert "pragma Singleton" in toaster
assert "function toast" in toaster
assert "function toast(title, message, icon, type = 0, image = \"\")" in toaster
assert "function dismiss" in toaster
assert "CortetsuToaster.toasts" in view
assert "onDismissed: CortetsuToaster.dismiss" in view
assert "visibleToasts" in view
assert "required property var modelData" in view
assert "toast: modelData" in view
assert "CortetsuToaster.dismiss(modelData.id)" in view
assert "width: implicitWidth" in view
assert "height: implicitHeight" in view
assert "implicitHeight: column.childrenRect.height" in view
assert "z: 100" in view
assert "focus: false" in view
assert "onVisibleToastsChanged" not in view
assert "function focusToast(id: int): bool" in view
assert "item.forceActiveFocus(Qt.TabFocusReason)" in view
assert "Keys.onEscapePressed" in view
assert "CortetsuToaster.dismiss(root.visibleToasts[0].id)" in view
assert "height: implicitHeight" in item
assert "focus: false" in item
assert "pressed: toastMouse.pressed" in item
assert "scale: 1" in item
assert "running: !root.hovered && !root.activeFocus" in item
assert 'objectProp: "id"' in view
assert "onPressed: root.forceActiveFocus()" in item
# Pomodoro announcements are read by the Pomodoro service (one per shell).
# Writes are atomic renames, so each change is reloaded at once; the sequence
# and the shell start time keep a reload from repeating a toast.
assert "property FileView announcements" in pomodoro
assert "property real consumed" in pomodoro
assert "CortetsuToaster.toast(event.title, event.message, \"timer\")" in pomodoro
assert "onFileChanged: reload()" in pomodoro
assert "Model.announcement(event, consumed, root.startedNs)" in pomodoro
assert "onLoaded" in pomodoro
assert "pomodoro" not in hub.lower(), "Bottom Hub no longer owns Pomodoro"
hub_toasts = (repo / "cortetsu/modules/HubToasts.qml").read_text(encoding="utf-8")
assert 'import "utilities/toasts" as Toasts' in hub_toasts
assert "edge: win.hubPlace.edge" in bottom_hub.split("HubToasts {", 1)[1].split("}", 1)[0]
# Toasts stack on the Hub's inner side for every Hub edge (Hub 2.0 anchors).
for edge in ('edge === "left"', 'edge === "right"', 'edge === "top"', 'edge === "bottom"'):
    assert edge in hub_toasts.split("x:", 1)[1].split("z: 100", 1)[0], edge
assert "room: 6 + spacing +" in hub_toasts, "the gap is part of the room the Hub window keeps"
assert "implicitHeight" in hub_toasts
assert "toasts.room" in bottom_hub
assert "x: toasts.x" in bottom_hub
assert "WlrLayershell.keyboardFocus" in bottom_hub
assert "WlrKeyboardFocus.OnDemand" in bottom_hub
assert "hubRoot.shown" in bottom_hub and "WlrKeyboardFocus.None" in bottom_hub
assert "function onFocusRequested(id: int)" in hub_toasts
assert "Qt.callLater(() => root.focusToast(id))" in hub_toasts
assert "onFocusRequested: hubRoot.setShown(true)" in bottom_hub
assert "function requestFocusNewest(): void" in toaster
for preference in ("toastCapsLockChanged", "toastNumLockChanged", "toastKbLayoutChanged"):
    assert f"CortetsuConfig.{preference}" in hypr
assert "CortetsuToaster.toast(qsTr(\"Caps Lock\")" in hypr
assert "CortetsuToaster.toast(qsTr(\"Num Lock\")" in hypr
assert "CortetsuToaster.toast(qsTr(\"Distribución del teclado\")" in hypr
# Lock keys arrive as a global shortcut: nothing polls their state.
assert 'name: "lockKeys"' in hypr and "/class/leds" not in hypr
assert "CortetsuConfig.toastDndChanged" in notifs
assert "CortetsuToaster.toast(qsTr(\"No molestar\")" in notifs
assert "CortetsuConfig.toastNowPlaying" in players
assert "root.getArtUrl(player)))" in players, "the notice carries the cover"
assert 'name: "focusToast"' in (repo / "cortetsu/modules/Shortcuts.qml").read_text(encoding="utf-8")
keybinds = (repo / "dotfiles/home/.config/hypr/hyprland/keybinds.lua").read_text(encoding="utf-8")
variables = (repo / "dotfiles/home/.config/hypr/variables.lua").read_text(encoding="utf-8")
assert 'kbFocusToast               = "SUPER + ALT + N"' in variables
lock_keys = keybinds.split('hl.dsp.global("cortetsu:lockKeys")')
assert len(lock_keys) == 2 and '{ "Caps_Lock", "Num_Lock" }' in lock_keys[0][-60:], "both lock keys reach the shell"
assert "{ locked = true, non_consuming = true, ignore_mods = true }" in lock_keys[1][:80], "and the focused window"
assert 'create_bind(vars.kbFocusToast, hl.dsp.global("cortetsu:focusToast"))' in keybinds
assert "hubRoot.shown || toasts.visibleToasts.length > 0" in bottom_hub, "toasts stay visible while the Hub hides"
assert 'import "../utilities/toasts" as Toasts' not in panels
print("PASS: Cortetsu owns toast state, rendering, and event calls")

# Every literal toast icon must be a real Material Symbols glyph: an unknown
# ligature is painted as its name over the toast (keyboard_numlock did that).
import re
toast_icons = set()
for path in (repo / "cortetsu").rglob("*.qml"):
    for match in re.finditer(r'CortetsuToaster\.toast\((?:[^()]|\([^()]*\))*?,\s*"([a-z0-9_]+)"\s*(?:,[^)]*)?\)', path.read_text(encoding="utf-8")):
        toast_icons.add(match.group(1))
assert "pin" in toast_icons and "keyboard_numlock" not in toast_icons, toast_icons
font = Path("/usr/share/fonts/TTF/MaterialSymbolsRounded[FILL,GRAD,opsz,wght].ttf")
try:
    from fontTools.ttLib import TTFont
except ImportError:
    TTFont = None
if font.exists() and TTFont:
    glyphs = set(TTFont(font).getGlyphOrder())
    missing = sorted(i for i in toast_icons if i not in glyphs)
    assert not missing, f"toast icons missing from Material Symbols: {missing}"
