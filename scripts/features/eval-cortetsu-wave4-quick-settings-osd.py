#!/usr/bin/env python3
"""Deterministic product-surface eval for Quick Settings and the OSD."""

from pathlib import Path


ROOT = Path(__file__).resolve().parents[2]
registry = (ROOT / "cortetsu/modules/SurfaceRegistry.js").read_text(encoding="utf-8")
osd = (ROOT / "cortetsu/modules/osd/Content.qml").read_text(encoding="utf-8")
qsd = (ROOT / "cortetsu/modules/osd/FullContent.qml").read_text(encoding="utf-8")
progress = (ROOT / "cortetsu/components/CortetsuProgressBar.qml").read_text(encoding="utf-8")

checks = {
    "legacy quick settings panel stays retired": 'name: "utilities"' not in registry
    and not (ROOT / "cortetsu/modules/utilities/Wrapper.qml").exists(),
    "osd composes the complete large surface": "FullContent" in osd,
    "large surface keeps system controls": "CortetsuActionTile" in qsd and "CortetsuSlider" in qsd,
    "osd preserves compact and expanded widths": "implicitWidth: content.expanded ? 1320 : 520" in osd,
    "large surface closes the OSD": "state.osd = false" in qsd,
    "large surface keeps power and network context": "CortetsuPower" in qsd and "CortetsuNetwork.active" in qsd,
    "osd uses the shared bounded level primitive": "CortetsuSlider" in qsd
    and "Math.max(0, Math.min(1, root.value))" in progress,
    "surfaces avoid legacy ownership": all(
        legacy not in osd and legacy not in qsd
        for legacy in ("Caelestia", "GlobalConfig", "qs.services", "qs.components", "Tokens", "Colours")
    ),
}

missing = [name for name, passed in checks.items() if not passed]
if missing:
    raise SystemExit("FAIL: Wave 4 eval missing " + ", ".join(missing))

print(f"Wave 4 Quick Settings/OSD eval: {len(checks)}/{len(checks)} (100%)")
