#!/usr/bin/env python3
"""Regression contract for live tray-menu entries and popup sizing."""

import re
from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
source = (ROOT / "cortetsu/modules/bar/popouts/CortetsuTrayMenu.qml").read_text(encoding="utf-8")
identity = (ROOT / "cortetsu/modules/bar/SystemTrayIdentity.js").read_text(encoding="utf-8")
bottom_hub = (ROOT / "cortetsu/modules/BottomHubTray.js").read_text(encoding="utf-8")
bottom_hub_qml = "".join((ROOT / "cortetsu/modules" / name).read_text(encoding="utf-8") for name in ("BottomHub.qml", "HubIpc.qml"))
hub_tray = (ROOT / "cortetsu/modules/BottomHubTray.js").read_text(encoding="utf-8")
popouts = (ROOT / "cortetsu/modules/bar/popouts/Content.qml").read_text(encoding="utf-8")
popout_state = (ROOT / "cortetsu/modules/bar/popouts/PopoutState.qml").read_text(encoding="utf-8")
popout_wrapper = (ROOT / "cortetsu/modules/bar/popouts/Wrapper.qml").read_text(encoding="utf-8")

assert "if (!entry || !entry.enabled || entry.isSeparator)" in source, "tray activation must ignore stale or non-actionable entries"
assert "model: opener.children" in source
assert "readonly property real naturalHeight" in source
assert "menuContentHeight: currentPage?.naturalHeight ?? 48" in source
assert "menuContentWidth: currentPage?.fittedWidth ?? menuMinWidth" in source
assert "implicitHeight: naturalHeight" not in source, "Column implicitHeight is read-only"
assert "function syncCurrentPageSize" not in source, "popup geometry must follow the StackView page directly"
assert "required property QsMenuEntry modelData" in source
assert "CortetsuPopupSurface" in source
assert "CortetsuStateLayer" in source
assert "Keys.onPressed" in source
assert "Qt.callLater" not in source, "a queued call outlives a menu destroyed when its tray app quits"
assert "onTriggered: menu.restoreFocus()" in source
assert "StackView.onRemoved: destroy()" not in source, "StackView owns pages created from Components"
assert "initialItem: menuComponent" in source
assert "childrenRect.height + padding * 2" in source, "menu height must track actual delegate insertion/removal"
assert "signal closeRequested()" in popout_state and "function close(): void" in popout_state
assert "onCloseRequested: root.close()" in popout_wrapper
assert "menuReady" not in popouts, "a menu reopened while fading out is reset in place, never rebuilt on screen"
assert "onShouldBeActiveChanged: if (shouldBeActive)" in popouts and "?.reset()" in popouts and "function reset(): void" in source, "reopening during the fade resets the menu"
assert "onHasCurrentChanged" not in popouts.split("TrayIdentity.popupName(modelData.key)")[1].split("component Popout")[0], "a close flips hasCurrent: the menu must not react to it"
assert "if (shouldBeActive)\n                        root.popouts.close();" in popouts, "a tray item that goes away closes its open menu"
for field in ("itemKey", "popupName", "shouldBeActive", "loaderActive", "menuHandle", "stackDepth", "menuContentHeight", "menuHeight", "popupY", "popupHeight"):
    assert f"{field}:" in bottom_hub_qml, f"runtime tray inspector must expose {field}"
assert "stack.push(menuComponent, { handle: entry, subMenu: true })" in source
assert "BottomHubTray.nextSelectable" in source
assert "BottomHubTray.indexOfEntry" in source
assert "activeFocusOnTab: enabled" in source
assert "focused: keyboardRow" in source
assert "index === menu.focusedIndex" in source and "root.popouts?.keyboardHeld" in source
assert "outlined: keyboardRow" in source
assert "menuMaxWidth: 220" in source
assert "TextMetrics" in source and "Text.ElideRight" in source
assert "property real naturalWidth" in source
assert "implicitSize: 16" in source
assert "entryItem.modelData?.icon ?? \"\"" in source
assert "entryItem.modelData?.text ?? \"\"" in source
assert "entryItem.modelData?.hasChildren ?? false" in source
assert "new WeakMap()" not in identity and "function entries(items)" in identity
assert "TrayIdentity.instanceKey(item)" in bottom_hub
assert "TrayIdentity.popupName(itemKey)" in hub_tray
assert "TrayIdentity.popupName(modelData.key)" in popouts
assert "function popupName(key)" in identity


# Children of a delegate read its data through the delegate's id: unqualified
# `modelData` in a child threw ReferenceError on every menu teardown.
_delegate = source[source.index("id: entryItem"):]
_base = _delegate.index("baseColor:")
_children = _delegate[_delegate.index("\n", _base):]
assert not re.search(r"(?<![.\w])modelData\b", _children), "children of entryItem must read entryItem.modelData"
print("PASS: tray menu keeps the live ObjectModel and sizes from rendered content")
