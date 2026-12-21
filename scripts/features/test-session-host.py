from pathlib import Path

repo = Path(__file__).resolve().parents[2]
for name in ("Wrapper.qml", "Content.qml"):
    source = (repo / "cortetsu/modules/session" / name).read_text(encoding="utf-8")
    for legacy in ("Caelestia", "GlobalConfig", "SessionManager", "qs.services", "qs.components", "Tokens", "Colours"):
        assert legacy not in source, f"{name}: {legacy}"

content = (repo / "cortetsu/modules/session/Content.qml").read_text(encoding="utf-8")
host = (repo / "cortetsu/modules/SessionHost.qml").read_text(encoding="utf-8")
action_row = (repo / "cortetsu/components/CortetsuActionRow.qml").read_text(encoding="utf-8")

# First-party power commands remain explicit and inspectable. Sleep modes go
# through CortetsuSession, which only asks logind for the mode named.
for marker in ('["systemctl", "reboot"]', '["systemctl", "poweroff"]', 'sleepMode: "suspend"', 'sleepMode: "hibernate"'):
    assert marker in content, marker
session = (repo / "cortetsu/services/CortetsuSession.qml").read_text(encoding="utf-8")
for marker in ('verb: "suspend"', 'verb: "hibernate"', 'verb: "suspend-then-hibernate"', '["systemctl", modes[mode].verb]'):
    assert marker in session, marker

# Hyprland's Lua config rejects `hyprctl dispatch <name> <args>`, so neither
# action may shell out to it. test-cortetsu-session-runtime.py covers behaviour.
assert '"hyprctl"' not in content

# Confirmations are keyed by stable action ids. The previous implementation
# accidentally passed modelData.command into run() and then attempted
# action.command, which could never dispatch the selected action correctly.
assert "property string pendingAction" in content
assert "action.confirm && pendingAction !== action.id" in content
assert "Quickshell.execDetached(action.command)" in content
assert "onClicked: root.run(entry.modelData)" in content
assert "CortetsuActionRow" in content
assert "CortetsuEvolvingMark" in host
assert 'phase: window.open ? "Awakening" : "Human"' in host
assert "width: 50; height: 50" in host
assert "id: contentColumn\n                    anchors.fill: parent" not in host
wrapper = (repo / "cortetsu/modules/session/Wrapper.qml").read_text(encoding="utf-8")
assert "implicitWidth: 440" in wrapper
assert "width: parent.width" in wrapper
assert "anchors.verticalCenter: parent.verticalCenter" not in wrapper
# Only two: outside closes, and the panel guard keeps clicks between buttons.
assert host.count("MouseArea {") == 2
assert 'objectName: "sessionOutside"' in host and 'objectName: "sessionPanelGuard"' in host
assert "required property var lockController" in host
assert "lockController: root.lockController" in host
assert "property var lockController: null" in content
assert 'deferredState = "requestingLock"' in content
assert "lockController.requestLock()" in content
assert "lockController.lockReady" in content
assert "function dispatchDeferred(): void" in content
assert 'deferredState = "idle"' in content
assert "Quickshell.execDetached(root.deferredCommand)" not in content
assert "activeFocusOnTab" in action_row
assert "required property int index" in action_row
assert "focus: root.index === 0" in action_row
assert "Keys.onEnterPressed" in action_row and "Keys.onSpacePressed" in action_row
assert "onEntered: actionRow.hovered = true" not in content
assert "onExited: actionRow.hovered = false" not in content
assert "root.run(modelData.command)" not in content
# The confirmation names the action and counts the seconds left (919f8bab).
assert 'qsTr("Confirmar: %1")' in content
assert 'qsTr("Pulsa otra vez para confirmar · %1 segundos").arg(root.confirmRemaining)' in content
assert 'qsTr("Pulsa otra vez para confirmar · 1 segundo")' in content

# Suspend locks the shell first and only then hands off to systemd.
assert "action.lockBefore" in content
assert "deferredTimer" in content
assert "interval: 1000" in content

print("PASS: session actions dispatch full first-party action records with safe lock/suspend flow and confirmation")

# Ink: each action carries a kanji seal; confirming presses it in vermillion.
for glyph in ("錠", "眠", "出", "冬", "再", "止"):
    assert f'seal: "{glyph}"' in content, glyph
assert "seal: entry.modelData.seal" in content
assert "onSelectedChanged: if (selected && seal !== \"\") hanko.stamp()" in action_row
assert "CortetsuInkPanel" in host
