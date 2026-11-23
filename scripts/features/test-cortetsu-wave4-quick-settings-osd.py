from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
utilities_wrapper = (ROOT / "cortetsu/modules/utilities/Wrapper.qml").read_text(encoding="utf-8")
osd = (ROOT / "cortetsu/modules/osd/Content.qml").read_text(encoding="utf-8")
progress = (ROOT / "cortetsu/components/CortetsuProgressBar.qml").read_text(encoding="utf-8")

for source in (utilities_wrapper, osd):
    for legacy in ("Caelestia", "GlobalConfig", "qs.services", "qs.components", "Tokens", "Colours"):
        assert legacy not in source, legacy

assert "readonly property bool shouldBeActive: false" in utilities_wrapper
assert "FullContent" in osd
assert "implicitWidth: content.expanded ? 1320 : 520" in osd
qsd = (ROOT / "cortetsu/modules/osd/FullContent.qml").read_text(encoding="utf-8")
assert "CortetsuActionTile" in qsd
for title in ("Audio", "Red y conexiones", "Medios", "Notificaciones"):
    assert f'title: qsTr("{title}")' in qsd
assert 'accessibleName: qsTr("Brillo")' in qsd
assert 'qsTr("Alimentación externa")' in qsd
assert "CortetsuSlider" in qsd
assert "CortetsuPower" in qsd
assert "Math.max(0, Math.min(1, root.value))" in progress
assert "state.osd = false" in qsd

print("PASS: Wave 4 Quick Settings and OSD stay first-party and state-legible")
