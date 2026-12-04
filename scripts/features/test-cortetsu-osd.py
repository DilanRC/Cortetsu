from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
full_osd = ROOT / "cortetsu/modules/osd/FullContent.qml"
content = full_osd.read_text(encoding="utf-8")
action_tile = (ROOT / "cortetsu/components/CortetsuActionTile.qml").read_text(encoding="utf-8")
panels = (ROOT / "cortetsu/modules/drawers/Panels.qml").read_text(encoding="utf-8")
window = (ROOT / "cortetsu/modules/drawers/ContentWindow.qml").read_text(encoding="utf-8")
shell = (ROOT / "cortetsu/shell.qml").read_text(encoding="utf-8")
state = (ROOT / "cortetsu/components/ScreenState.qml").read_text(encoding="utf-8")
shortcuts = (ROOT / "cortetsu/modules/Shortcuts.qml").read_text(encoding="utf-8")
hypr = (ROOT / "dotfiles/home/.config/hypr/hyprland/keybinds.lua").read_text(encoding="utf-8")

assert full_osd.is_file()
assert not (ROOT / "cortetsu/modules/qsd").exists()
assert "QsdHost {}" not in shell
assert 'const target = drawer === "qsd" ? "osd" : drawer;' in shortcuts
for marker in (
    "Brightness.getMonitorForScreen",
    "CortetsuAudio.setVolume",
    "CortetsuNotifications.dnd",
    "Red no disponible",
    "Connectivity.bluetooth.setEnabled",
    "connectedBluetoothCount",
    "CortetsuPower",
    "batteryPercent",
    "openSettings",
    "CortetsuActionTile",
    "CortetsuEvolvingMark",
    'phase: "Ascended"',
    'id: networkTile',
    'id: microphoneTile',
    'id: dndTile',
    'id: bluetoothTile',
    'Grabar pantalla',
    'Mantener activo',
    'objectName: "quickGameMode"',
    'function closeQsd(): void',
    'readonly property int batteryPercent: CortetsuPower.percent',
):
    assert marker in content, marker
assert "required property ShellScreen screen" in content
assert not (ROOT / "cortetsu/modules/QsdHost.qml").exists()
assert 'qsd: null' not in window
assert "property bool qsd" not in state
assert "qsdEdgeHovered" not in state
assert "qsdDrawerHovered" not in state
assert "qsdOpenedByShortcut" not in state
assert 'name: "qsd"' in shortcuts
assert 'root.toggleSurface(CortetsuShellState.forActive(), "osd")' in shortcuts
assert 'const target = drawer === "qsd" ? "osd" : drawer;' in shortcuts
assert 'onClicked: root.closeQsd()' in content
assert 'hl.dsp.global("cortetsu:osd")' in hypr

# The network tile toggles Wi-Fi only where the service can (wifiOperable);
# Ethernet is shown as status.
assert "clickable: root.wifiOperable" in content
assert 'icon: CortetsuAudio.muted || !root.volumeAvailable ? "volume_off" : "volume_up"' in content
assert 'highlighted: CortetsuNotifications.dnd' in content
assert content.count('warning: false') >= 2
assert 'warning: CortetsuNotifications.dnd' not in content
assert 'UPower.displayDevice.percentage' not in content
assert 'color: CortetsuAudio.muted || !root.volumeAvailable ? CortetsuDesign.colorOnSurfaceVariant : CortetsuDesign.colorOnSurface' in content
assert 'onMoved: nextValue => root.brightnessMonitor?.setBrightness(nextValue)' in content
assert 'onMoved: nextValue => CortetsuAudio.setVolume(nextValue)' in content
assert 'onMoved: root.brightnessMonitor?.setBrightness(value)' not in content
assert 'onMoved: CortetsuAudio.setVolume(value)' not in content
assert "import qs." not in content
assert 'import "../../components"' in content
assert 'import "../../services"' in content
assert "CortetsuSurface" in action_tile
assert "focus: false" in action_tile
assert "activeFocusOnTab" in action_tile
assert "Keys.onEnterPressed" in action_tile
assert "Keys.onSpacePressed" in action_tile
assert "onEntered: tile.hovered = true" not in content
assert "onPressedChanged: tile.pressed" not in content
assert "focus: true" in content
# The OSD mark is the static brand (no pressed phases since the OSD redesign).
assert 'phase: "Ascended"' in content and "animated: false" in content

print("PASS: OSD is a first-party right-side surface with brightness, audio, DND, Bluetooth, power and network context")
