from pathlib import Path

repo = Path(__file__).resolve().parents[2]
overview = repo / "cortetsu/modules/overview"
overview_content = (overview / "Content.qml").read_text()
legacy = ("Caelestia", "qs.components", "Colours.", "Tokens.", "StyledRect", "StyledText", "StyledClippingRect", "MaterialIcon")

for name in ("Wrapper.qml", "WindowCard.qml", "Content.qml"):
    text = (overview / name).read_text()
    for symbol in legacy:
        assert symbol not in text, f"{name}: {symbol}"

card = (overview / "WindowCard.qml").read_text()
assert "CortetsuDesign.colorSurface" in card
assert "CortetsuText" in card and "CortetsuIcon" in card
assert 'text: qsTr("Seleccionada")' in card and "visible: root.selected" in card
assert "activeFocusOnTab: true" in card
assert 'ToolTip.text: qsTr("Cerrar ventana")' in card
assert "onPressed: parent.forceActiveFocus()" in card
assert "property real visualScale" in card
assert "scale: 1" in card
assert card.count("scale: root.visualScale") >= 3
assert "Behavior on visualScale" in card
assert "duration: CortetsuDesign.motionFastMs" in card
content_window = (repo / "cortetsu/modules/drawers/ContentWindow.qml").read_text()
assert "color: CortetsuDesign.colorScrim" in content_window
assert "id: viewportBackground" in overview_content
assert "acceptedButtons: Qt.LeftButton" in overview_content
assert "Keys.onSpacePressed" in overview_content
assert "DragHandler" in card
assert "dragHandler.active" in card
assert "CanTakeOverFromAnything" in card

# The card-wide pointer area sits above the preview that holds the window
# buttons (z only orders siblings), so a left click on X or float must be
# routed to them instead of activating the window.
assert "root.actionAt(closeMouse, event.x, event.y)" in card
assert "root.actionAt(floatMouse, event.x, event.y)" in card

# Cards are keyed by window: a plain array model rebuilt every card and restarted
# every capture whenever any title or the focus changed.
_overview = (Path(__file__).resolve().parents[2] / "cortetsu/modules/overview/Content.qml").read_text(encoding="utf-8")
assert "model: ScriptModel {\n                        values: root.clients" in _overview, "overview cards use a ScriptModel"
print("PASS: Overview wrapper and window cards use Cortetsu visual primitives")

# A hidden Overview does not track the window list (R-06): opening, closing
# and moving windows must not rebuild cards nobody sees.
wrapper = (overview / "Wrapper.qml").read_text()
assert "tracking: root.shouldBeActive || root.visible" in wrapper
assert "if (!root.tracking)\n            return [];" in overview_content
