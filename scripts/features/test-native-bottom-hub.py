#!/usr/bin/env python3
from __future__ import annotations

import argparse
from pathlib import Path

repo = Path(__file__).resolve().parents[2]
modules = repo / "cortetsu/modules"
controller_path = modules / "BottomHub.qml"

FIRST_PARTY_FILES = (
    "CortetsuBottomHubView.qml",
    "CortetsuModeSegment.qml",
    "CortetsuWorkspaceDots.qml",
    "CortetsuAppRail.qml",
    "CortetsuTraySegment.qml",
    "CortetsuStatusSegment.qml",
    "HubButton.qml",
    "StatusPill.qml",
    "CortetsuIcon.qml",
    "CortetsuText.qml",
    "CortetsuSurface.qml",
    "CortetsuTypography.js",
)

FORBIDDEN_VIEW_TOKENS = (
    "Hyprland.",
    "SystemTray.",
    "Audio.",
    "Nmcli.",
    "Bluetooth.",
    "UPower.",
    "Notifs.",
    "Recorder.",
    "DesktopEntries.",
    "GlobalConfig.",
    "Apps.",
    "\nWallpapers.",
    "qs.services",
    "Caelestia.Config",
    "Quickshell.Bluetooth",
    "Quickshell.Services.UPower",
    "Quickshell.Services.SystemTray",
    "Colours.",
    "Tokens.",
    "StyledRect",
    "StyledText",
    "MaterialIcon",
    "ColouredIcon",
)

FORBIDDEN_CONTROLLER_VISUALS = (
    "Colours.",
    "Tokens.",
    "StyledRect",
    "StyledText",
    "MaterialIcon",
    "ColouredIcon",
    "CortetsuDesign",
    "CortetsuSurface {",
    "HubButton {",
    "StatusPill {",
)


def read(path: Path) -> str:
    assert path.is_file(), f"missing Bottom Hub file: {path}"
    return path.read_text(encoding="utf-8")


def assert_controller(text: str) -> None:
    ipc = read(modules / "HubIpc.qml")
    assert text.count("CortetsuBottomHubView {") == 1
    assert "CortetsuWorkspaceDots {" not in text
    assert "CortetsuAppRail {" not in text
    assert "CortetsuTraySegment {" not in text
    assert "CortetsuStatusSegment {" not in text

    for token in FORBIDDEN_CONTROLLER_VISUALS:
        assert token not in text, f"BottomHub controller leaked visual primitive: {token}"

    for fingerprint in (
        'target: "bottomHub"',
        'target: "customDock"',
        "function togglePinned(item): void",
        "function focusWindowNow(client): void",
        "CortetsuHypr.toplevels.values.some(",
        "candidate => candidate.lastIpcObject?.address === address",
        "function closeWindow(client): void",
        "function activateItem(item): void",
        "function cycleItem(item, direction): void",
        "function showTrayMenu(itemKey, centerX): void",
        "function activateTrayItem(itemKey): void",
        "function activateTraySecondary(itemKey): void",
        "onWorkspaceWheel: step => CortetsuHypr.focusWorkspace(step > 0 ? \"+1\" : \"-1\")",
        "function toggleSession(): void",
        "CortetsuConfig.favouriteApps",
        "SystemTray.items.values",
        "Apps.launch(item.entry)",
        "CortetsuHypr.focusWindow(address)",
        "CortetsuHypr.closeWindow(address)",
        "Audio.incrementVolume()",
        "Audio.decrementVolume()",
        "CortetsuNetwork.activeEthernet",
        "Connectivity.bluetooth.connectedCount",
        "CortetsuPower",
        "CortetsuRecorder.stop()",
        "onToggleDndRequested: CortetsuNotifications.toggleDnd()",
        "CortetsuIdleInhibitor.enabled = !CortetsuIdleInhibitor.enabled",
        "CortetsuShellState.toggleLauncher(win.modelData)",
        "hubRoot.toggleSidebarFor(win.modelData)",
    ):
        assert fingerprint in text + ipc, f"BottomHub controller lost behavior: {fingerprint}"
    assert "IpcHandler" not in text, "the Hub's IPC lives in HubIpc.qml"
    assert "HubIpc {" in text and "HubToasts {" in text

    focus = text[text.index("function focusWindowNow(client): void"):text.index("function closeWindow(client): void")]
    assert "CortetsuHypr.toplevels.values.some(" in focus, (
        "deferred focus must revalidate that the client still exists before dispatching"
    )
    assert "if (!CortetsuHypr.toplevels.values.some(" in focus
    assert focus.index("CortetsuHypr.toplevels.values.some(") < focus.index("CortetsuHypr.focusWindow("), (
        "client liveness check must occur before the Hyprland focus dispatch"
    )

    toaster = (repo / "cortetsu/services/CortetsuToaster.qml").read_text(encoding="utf-8")
    # Pomodoro announcements belong to the Pomodoro service, not to the hub.
    pomodoro = (repo / "cortetsu/modules/pomodoro/Pomodoro.qml").read_text(encoding="utf-8")
    assert "/pomodoro-notification.json" in pomodoro and "}/cortetsu`" in pomodoro
    assert "pomodoro-notification.json" not in text
    assert "/cortetsu/pomodoro-notification.json" not in toaster
    assert "/caelestia/pomodoro-notification.json" not in toaster
    assert "focusable: true" in text
    assert "WlrKeyboardFocus.OnDemand" in text


def assert_view_file(path: Path, text: str) -> None:
    for token in FORBIDDEN_VIEW_TOKENS:
        assert token not in text, f"{path.name} leaked backend/legacy visual dependency: {token}"


def assert_view_contract(source: dict[str, str]) -> None:
    view = source["CortetsuBottomHubView.qml"]
    for component in (
        "CortetsuModeSegment {",
        "CortetsuAppRail {",
        "CortetsuTraySegment {",
        "CortetsuStatusSegment {",
    ):
        assert view.count(component) == 1, f"Bottom Hub view must own exactly one {component}"

    mode = source["CortetsuModeSegment.qml"]
    assert mode.count("CortetsuWorkspaceDots {") == 1
    assert "signal launcherRequested()" in mode
    assert "signal wallpaperRequested()" not in mode
    assert "signal clipboardRequested()" not in mode
    assert "required property bool clipboardActive" not in mode
    assert 'icon: "content_paste_search"' not in mode
    assert "signal workspaceRequested(int workspaceId)" in mode
    assert "width: implicitWidth" in mode
    assert "height: implicitHeight" in mode

    workspace = source["CortetsuWorkspaceDots.qml"]
    assert "signal workspaceRequested(int workspaceId)" in workspace
    assert "CortetsuDesign.motionStandardMs" in workspace
    assert "function focusWorkspace(workspaceId): void" in workspace
    assert "function activateWorkspace(workspaceId): void" in workspace
    assert "restoreFocus.workspaceId = workspaceId" in workspace
    assert "restoreFocus.restart()" in workspace
    assert "onTriggered: root.focusWorkspace(workspaceId)" in workspace

    rail = source["CortetsuAppRail.qml"]
    for signal in (
        "signal activateRequested(string key)",
        "signal togglePinnedRequested(string key)",
        "signal closeRequested(string key)",
        "signal cycleRequested(string key, int direction)",
    ):
        assert signal in rail
    assert "hovered: appMouse.containsMouse" in rail
    assert "scale: appMouse" not in rail
    assert "width: implicitWidth" in rail
    assert "modelData.title" in rail
    assert "CortetsuTooltip" in rail
    assert "onPressed: appItem.forceActiveFocus()" in rail

    tray = source["CortetsuTraySegment.qml"]
    assert "signal hoverRequested(string itemKey, real centerX)" in tray
    assert "signal activateRequested(string itemKey)" in tray
    assert "signal secondaryRequested(string itemKey, real centerX)" in tray
    # A hidden tray takes no room along the Hub, whichever way it runs.
    assert "width: visible || vertical ? implicitWidth : 0" in tray
    assert "height: visible || !vertical ? implicitHeight : 0" in tray
    assert "modelData.title" in tray
    assert "CortetsuTooltip" in tray
    # A click focuses the icon (keys then reach its menu) without showing
    # the tooltip; Tab focus does show it.
    assert "trayItem.pointerFocus = true;\n                        trayItem.forceActiveFocus();" in tray
    assert "focused: trayItem.activeFocus && !trayItem.pointerFocus && !trayItem.menuOpen" in tray
    assert "CortetsuIsland {}" in tray
    assert "CortetsuTooltip" in tray

    status = source["CortetsuStatusSegment.qml"]
    for signal in (
        "signal attachedControlRequested(string mode, real centerX)",
        "signal detachedControlRequested(string mode)",
        "signal volumeMuteRequested()",
        "signal notificationsRequested()",
        "signal calendarRequested()",
        "signal sessionRequested()",
    ):
        assert signal in status
    assert "StatusPill {" in status
    assert "width: implicitWidth" in status
    assert 'root.notificationCount > 9 ? qsTr("9+")' in status
    assert "onPressed: parent.forceActiveFocus()" in status

    button = source["HubButton.qml"]
    assert "CortetsuIcon {" in button
    assert "CortetsuSurface {" in button
    assert "CortetsuDesign.hoverScale" in button
    # A press still takes the keyboard focus; only focus the keyboard uses shows.
    assert "root.pointerFocus = true;\n            root.forceActiveFocus();" in button
    assert "readonly property bool focusVisible: activeFocus && !pointerFocus" in button

    pill = source["StatusPill.qml"]
    assert "CortetsuIcon {" in pill
    assert "CortetsuText {" in pill
    assert "MaterialIcon" not in pill
    assert "StyledText" not in pill
    assert "onPressed: item.forceActiveFocus()" in pill

    icon = source["CortetsuIcon.qml"]
    if "Native.CortetsuIcon {}" in icon:
        # The module alias is a compatibility adapter, not a second font
        # owner. Verify its import boundary and inspect the canonical QML.
        assert 'import "../components" as Native' in icon
        icon = read(repo / "cortetsu/components/CortetsuIcon.qml")
    assert 'CortetsuDesign.fontIcon' in icon
    assert 'property font fontStyle' in icon
    text = source["CortetsuText.qml"]
    if "Native.CortetsuText {}" in text:
        assert 'import "../components" as Native' in text
        text = read(repo / "cortetsu/components/CortetsuText.qml")
    assert 'font.family: CortetsuDesign.fontUi' in text


def load_source_contract() -> tuple[str, dict[str, str]]:
    controller = read(controller_path)
    views: dict[str, str] = {}
    for name in FIRST_PARTY_FILES:
        path = modules / name
        text = read(path)
        assert_view_file(path, text)
        views[name] = text
    return controller, views


parser = argparse.ArgumentParser()
parser.add_argument("--runtime", type=Path)
args = parser.parse_args()

controller, views = load_source_contract()
assert_controller(controller)
assert_view_contract(views)

compiler = repo / "cortetsu/bin/native-bottom-hub.py"
assert not compiler.exists(), "transitional native-bottom-hub.py compiler must be retired"

if args.runtime:
    runtime_controller = read(args.runtime)
    assert runtime_controller == controller, "runtime BottomHub.qml must be the first-party source verbatim"
    runtime_modules = args.runtime.parent
    for name, expected in views.items():
        actual = read(runtime_modules / name)
        assert actual == expected, f"runtime {name} drifted from first-party source"

print("PASS: Bottom Hub presentation is fully first-party; BottomHub.qml is controller-only and compiler-free")
