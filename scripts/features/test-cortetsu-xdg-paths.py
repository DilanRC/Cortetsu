from pathlib import Path

repo = Path(__file__).resolve().parents[2]
paths = (repo / "cortetsu/utils/Paths.qml").read_text(encoding="utf-8")

for root in ("data", "state", "cache", "config"):
    assert f"readonly property string {root}" in paths
assert paths.count("}/cortetsu`") == 4
assert "import Caelestia" not in paths
assert "Caelestia.Config" not in paths
assert "/cortetsu" in paths
assert "CORTETSU_RECORDINGS_DIR" in paths
assert "function absolutePath" in paths
for name, fallback in (
    ("pictures", "Imágenes"),
    ("videos", "Vídeos"),
):
    assert f"property string {name}" in paths
    assert fallback in paths
print("PASS: compatibility Paths routes all XDG runtime roots to Cortetsu")
