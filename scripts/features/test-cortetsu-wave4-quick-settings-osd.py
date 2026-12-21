from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
osd = (ROOT / "cortetsu/modules/osd/Content.qml").read_text(encoding="utf-8")
qsd = (ROOT / "cortetsu/modules/osd/FullContent.qml").read_text(encoding="utf-8")
progress = (ROOT / "cortetsu/components/CortetsuProgressBar.qml").read_text(encoding="utf-8")

for source in (osd, qsd):
    for legacy in ("Caelestia", "GlobalConfig", "qs.services", "qs.components", "Tokens", "Colours"):
        assert legacy not in source, legacy

# The old utilities panel is retired: the full OSD carries its actions.
assert not (ROOT / "cortetsu/modules/utilities/Wrapper.qml").exists()
for owner in ("CortetsuIdleInhibitor", "CortetsuRecorder"):
    assert owner in qsd, owner
assert "FullContent" in osd
assert "implicitWidth: content.expanded ? 1320 : 520" in osd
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
