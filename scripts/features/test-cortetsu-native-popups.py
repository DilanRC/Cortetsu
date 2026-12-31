#!/usr/bin/env python3
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
popouts = ROOT / "cortetsu/modules/bar/popouts"
content = (ROOT / "cortetsu/modules/bar/popouts/Content.qml").read_text(encoding="utf-8")
hub = "".join((ROOT / "cortetsu/modules" / name).read_text(encoding="utf-8") for name in ("BottomHub.qml", "HubIpc.qml"))
wrapper = (ROOT / "cortetsu/modules/bar/popouts/Wrapper.qml").read_text(encoding="utf-8")
detached = (popouts / "CortetsuDetachedPopup.qml").read_text(encoding="utf-8")
content_window = (ROOT / "cortetsu/modules/drawers/ContentWindow.qml").read_text(encoding="utf-8")
interactions = (ROOT / "cortetsu/modules/drawers/Interactions.qml").read_text(encoding="utf-8")
status_segment = (ROOT / "cortetsu/modules/CortetsuStatusSegment.qml").read_text(encoding="utf-8")

for name, service in (
    ("CortetsuNetworkPopup.qml", "CortetsuNetwork"),
    ("CortetsuAudioPopup.qml", "CortetsuAudio"),
    ("CortetsuBluetoothPopup.qml", "Bluetooth"),
):
    text = (popouts / name).read_text(encoding="utf-8")
    assert "CortetsuPopupSurface" in text and "CortetsuListRow" in text
    assert "CortetsuDesign" in text and service in text
    assert "No hay dispositivos cerca" in text or "No hay redes disponibles" in text or "Sin dispositivo" in text

battery = (popouts / "CortetsuBatteryPopup.qml").read_text(encoding="utf-8")
assert "CortetsuPopupSurface" in battery
assert "Icons.getBatteryIcon" in battery
# Hub 2.0 contract: the popup follows the four-way batteryState, not the
# legacy `charging` flag (which also counts full/pending as charging).
assert 'CortetsuPower.batteryState === "charging"' in battery
assert 'CortetsuPower.batteryState === "plugged" && root.percentage >= 99' in battery
assert "CortetsuPower.charging" not in battery
power = (ROOT / "cortetsu/services/CortetsuPower.qml").read_text(encoding="utf-8")
for state in ('"none"', '"charging"', '"plugged"', '"discharging"'):
    assert state in power.split("readonly property string batteryState", 1)[1].split("readonly property", 1)[0], state
assert 'qsTr("Carga completa")' in battery
# With and without a battery the popup shows one block or the other.
assert 'visible: root.hasBattery' in battery and 'visible: !root.hasBattery' in battery
assert "CortetsuProgressBar" in battery
assert "fillColor: root.critical" in battery
assert "UPower.onBattery" not in battery

password = (popouts / "CortetsuWifiPasswordPopup.qml").read_text(encoding="utf-8")
for token in (
    "TextField",
    "Keys.onEscapePressed",
    "Connectivity.wifi.connectNetwork(root.network, password.text, null)",
    'op.state === "failed"',
    "root.errorText = op.lastError",
    "forceActiveFocus",
):
    assert token in password, token
# The popup no longer owns a timer: the shared Wi-Fi service bounds the operation.
assert "Timer" not in password
wifi_service = (ROOT / "cortetsu/services/ConnectivityWifi.qml").read_text(encoding="utf-8")
assert "id: deadline" in wifi_service and 'root.fail("timeout"' in wifi_service

assert "sourceComponent: CortetsuNetworkPopup" in content
assert "sourceComponent: CortetsuAudioPopup" in content
assert "sourceComponent: CortetsuBluetoothPopup" in content
assert "sourceComponent: CortetsuWifiPasswordPopup" in content
network = (popouts / "CortetsuNetworkPopup.qml").read_text(encoding="utf-8")
assert "activeEthernet" in network and ': "lan"' in network
assert 'qsTr("Ethernet")' in network and "Connectivity.internetLabel" in network
assert "Red no disponible" in network
assert "CortetsuNetwork.refresh()" in network
assert 'tooltipText: qsTr("Actualizar redes")' in network
assert "readonly property bool refreshing: CortetsuNetwork.refreshing" in network
network_service = (ROOT / "cortetsu/modules/CortetsuNetwork.qml").read_text(encoding="utf-8")
assert "function refresh() { ConnectivityWifi.refresh(); }" in network_service
assert "readonly property bool refreshing: ConnectivityWifi.refreshing === true" in network_service
assert "scannerEnabled" not in network_service
for token in ('setScanOwner("explicit-refresh", true)', 'setScanOwner("explicit-refresh", false)', "device.scannerEnabled = scanning"):
    assert token in wifi_service, token
assert "Timer {" not in network_service
assert "function closeAllPopouts(hover = false): void" in hub
assert "closeAllPopouts();" in hub
assert "id: hideTimer" in hub and "interval: 500" in hub
assert "hideTimer.restart();" in hub
assert "root.forceActiveFocus();" in wrapper
assert "panels.popouts.isDetached" in content_window and "WlrKeyboardFocus.Exclusive" in content_window
assert 'if (root.statusPopoutsEnabled)\n                    root.attachedControlRequested("network", root.centerFor(networkButton))' in status_segment
assert 'if (root.statusPopoutsEnabled)\n                    root.attachedControlRequested("bluetooth", root.centerFor(bluetoothButton))' in status_segment
assert 'onClicked: root.detachedControlRequested("network")' not in status_segment
assert 'onClicked: root.detachedControlRequested("bluetooth")' not in status_segment
assert 'setSource(Qt.resolvedUrl("CortetsuDetachedPopup.qml")' in wrapper
assert 'root.currentName = "";' in wrapper
assert "sourceComponent: Rectangle" not in wrapper
assert "Nexus" not in wrapper
assert detached.lstrip().startswith("import QtQuick")
assert "\nItem {" in detached
assert "CortetsuSurface {" not in detached
assert "radiusValue:" not in detached and "baseColor:" not in detached and "outlined:" not in detached
assert "Keep clicks inside the detached surface" in detached
assert "z: -1" in detached
assert "HyprlandFocusGrab" not in wrapper
assert "WlrKeyboardFocus" not in wrapper
assert "Binding" not in wrapper
assert content_window.count("panels.popouts.close();") >= 3
panels = (ROOT / "cortetsu/modules/drawers/Panels.qml").read_text(encoding="utf-8")
assert "CortetsuWindowInfoPopup" in panels
popup_surface = (ROOT / "cortetsu/components/CortetsuPopupSurface.qml").read_text(encoding="utf-8")
assert "CortetsuInkPanel" in popup_surface
assert "radiusLarge" in popup_surface
window_info = (popouts / "CortetsuWindowInfoPopup.qml").read_text(encoding="utf-8")
assert "CortetsuSurface" in window_info and "CortetsuButton" in window_info
assert "CortetsuTokens" not in window_info and "CortetsuColours" not in window_info
clip_wrapper = (ROOT / "cortetsu/modules/bar/popouts/ClipWrapper.qml").read_text(encoding="utf-8")
assert "content.bottomAttached || content.closing" in clip_wrapper
assert "width: implicitWidth" in clip_wrapper
assert "height: implicitHeight" in clip_wrapper
assert "anchors.leftMargin: (-implicitWidth - 5)" not in clip_wrapper
assert "ClipWrapper owns the screen-space placement" in clip_wrapper
assert "        x: 0\n" in clip_wrapper
# It grows from and shrinks towards its Hub control, wherever the Hub sits.
assert "origin.x: root.origin.x" in clip_wrapper and "origin.y: root.origin.y" in clip_wrapper
assert "panel: panels.popoutsWrapper" not in content_window
assert "panel: panels.osdWrapper" not in content_window
qsd = (ROOT / "cortetsu/modules/osd/FullContent.qml").read_text(encoding="utf-8")
assert "implicitHeight: body.implicitHeight" in qsd

# Native shell icons must stay on the GUI thread. Async image decoding in
# these always-created surfaces triggers Qt's cross-thread pixmap warning.
for path in (
    ROOT / "cortetsu/modules/HubButton.qml",
    ROOT / "cortetsu/modules/CortetsuAppRail.qml",
    ROOT / "cortetsu/modules/CortetsuTraySegment.qml",
    ROOT / "cortetsu/modules/CortetsuWorkspaceDots.qml",
):
    assert "asynchronous: true" not in path.read_text(encoding="utf-8"), path

assert "closeTimer" in wrapper
assert "BarPopouts.CortetsuWindowInfoPopup" in panels
assert 'visible: popoutsWrapper.content.detachedMode === "winfo"' in panels
# An open popout keeps the drawer window keyboard-focusable. One binding owns
# the mode: `focusable` writes the same Quickshell property, so it is not bound.
assert "\n    focusable:" not in content_window
assert "if (panels.popouts.hasCurrent || wantsFocusGrab" in content_window
assert "return WlrKeyboardFocus.OnDemand;" in content_window
assert "!popouts.bottomAttached &&" in interactions
assert "visible: (panel?.visible ?? false) && (panel?.width ?? 0) > 0 && (panel?.height ?? 0) > 0 && (panel?.offsetScale ?? 1) < 1" in content_window
for token in ('function control(mode: string): bool', 'function detachedControl(mode: string): bool', 'componentsFor(screen)?.popouts', '"activewindow"', '"kblayout"', '"lockstatus"', '"winfo"'):
    assert token in hub, token
assert 'if (mode === "winfo")' in hub
assert "hub.toggleDetachedControlFor(screen, mode);" in hub
for name in ("CortetsuBatteryPopup.qml", "CortetsuActiveWindowPopup.qml", "CortetsuKeyboardPopup.qml", "CortetsuLockStatusPopup.qml", "CortetsuTrayMenu.qml"):
    owned = (popouts / name).read_text(encoding="utf-8")
    # Built from the shared components, not from base/ Caelestia pieces.
    assert any(part in owned for part in ("CortetsuSurface", "CortetsuPopupSurface", "CortetsuListRow",
                                          "CortetsuButton", "CortetsuFact", "CortetsuPopoutHeader")), name
    assert "CortetsuDesign" in owned
    assert "import qs.services" not in owned
    assert "import qs.components" not in owned
lock_status = (popouts / "CortetsuLockStatusPopup.qml").read_text(encoding="utf-8")
assert 'import "../../../services"' in lock_status
assert "Hypr.capsLock" in lock_status and "Hypr.numLock" in lock_status
tray_menu = (popouts / "CortetsuTrayMenu.qml").read_text(encoding="utf-8")
assert "CortetsuPopupSurface" in tray_menu
assert "id: stack" in tray_menu
assert "activeFocusOnTab" in tray_menu
assert "Keys.onPressed" in tray_menu
assert "Qt.Key_Right" in tray_menu and "Qt.Key_Left" in tray_menu
assert "Qt.Key_Escape" in tray_menu
# The keyboard row is drawn focused and outlined (focus stays on the menu).
assert "focused: keyboardRow" in tray_menu
assert "outlined: keyboardRow" in tray_menu
assert "implicitWidth: menuContentWidth + CortetsuDesign.spacingStandard * 2" in tray_menu
assert "property real menuContentHeight" in tray_menu
for legacy in ("sourceComponent: Battery", "sourceComponent: ActiveWindow", "sourceComponent: KbLayout", "sourceComponent: LockStatus", "sourceComponent: TrayMenu"):
    assert legacy not in content, legacy
assert "sourceComponent: Network {" not in content
assert "sourceComponent: AudioPopout {" not in content
assert "sourceComponent: Bluetooth {" not in content
print("PASS: Wi-Fi, audio and Bluetooth popouts are first-party views over owned services")
