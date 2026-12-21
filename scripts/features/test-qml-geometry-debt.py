#!/usr/bin/env python3
"""The geometry-debt metric counts bare sizes, skips tokens, resets, comments
and the excluded directories, and reports measured copies and ornaments apart."""
import importlib.util
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
spec = importlib.util.spec_from_file_location("debt", ROOT / "scripts/verification/qml-geometry-debt.py")
debt = importlib.util.module_from_spec(spec)
spec.loader.exec_module(debt)

QML = """Item {
    width: 24
    height: 12;
    spacing: 8 // gap
    implicitWidth: 1
    anchors.margins: 0
    Layout.preferredHeight: CortetsuDesign.rowHeight
    font.pixelSize: 14
    /* width: 99
       height: 99 */
    width: 24 * 2
    anchors.topMargin: -4
    anchors.leftMargin: 3
}
"""

with tempfile.TemporaryDirectory() as tmp:
    root = Path(tmp)
    (root / "modules/demo").mkdir(parents=True)
    (root / "modules/demo/View.qml").write_text(QML)
    (root / "modules/demo/Copy.qml").write_text('import "WeTheme.js" as We\nItem {\n    spacing: 7\n}\n')
    for skipped in ("theme", "tests", "modules/demo/fixtures"):
        (root / skipped).mkdir(parents=True, exist_ok=True)
        (root / skipped / "X.qml").write_text("Item { }\nwidth: 40\n")
    report = debt.scan(root)
    assert report["by_property"] == {"width": 1, "height": 1, "spacing": 1}, report["by_property"]
    assert report["by_module"] == {"modules/demo": 3}, report["by_module"]
    assert report["token_bindings"] == 1 and report["files"] == 1, report
    assert report["measured_copy"] == 1 and report["ornamental"] == 2, report
print("PASS: qml-geometry-debt counts bare geometry and skips tokens, resets, comments and excluded dirs")
