#!/usr/bin/env python3
"""Text size by role (CortetsuTypography.js) and who applies it.

Runs the real library under node: role ranges, clamping and stepping of a
factor, and the size a token draws at. Then checks the one place that
applies it (both CortetsuText) and that Settings and the defaults agree.
"""
from __future__ import annotations

import json
import subprocess
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
LIB = (REPO / "cortetsu/modules/CortetsuTypography.js").read_text().replace(".pragma library", "")


def js(expression: str):
    out = subprocess.run(["node", "-e", f"{LIB}\nconsole.log(JSON.stringify({expression}));"],
                         capture_output=True, text=True, check=True).stdout
    return json.loads(out)


roles = js("[labelSmallPx, bodySmallPx, bodyPx, bodyLargePx, labelLargePx, titleSmallPx, titleLargePx, displaySmallPx, displayHeroPx].map(textRole)")
assert roles == ["secondary", "secondary", "body", "body", "body", "title", "title", "display", "display"], roles
assert js("TEXT_ROLES") == ["secondary", "body", "title", "display"]
assert js("[cleanTextScale(2), cleanTextScale(0.1), cleanTextScale(1.13), cleanTextScale('x'), cleanTextScale(NaN)]") == [1.25, 0.85, 1.15, 1, 1]
assert js("scaledPx(titleLargePx, {title: 1.2})") == 26, "a title grows with its own factor"
assert js("scaledPx(bodyPx, {title: 1.2})") == 13, "other roles keep their size"
assert js("scaledPx(bodyPx, null)") == 13 and js("scaledPx(bodyPx, {body: 'x'})") == 13

assert "font.pixelSize: CortetsuConfig.textPx(textSize)" in (REPO / "cortetsu/components/CortetsuText.qml").read_text()
# modules/ keeps only an adapter, so the scale has one applier.
assert "Native.CortetsuText {}" in (REPO / "cortetsu/modules/CortetsuText.qml").read_text()

defaults = json.loads((REPO / "cortetsu/platform-rs/templates/preferences-defaults.json").read_text())
assert defaults["textScale"] == {role: 1 for role in js("TEXT_ROLES")}
config = (REPO / "cortetsu/modules/CortetsuConfig.qml").read_text()
assert "Typography.cleanTextScale(data.textScale[role])" in config, "loading sanitises every factor"
section = (REPO / "cortetsu/modules/settings/sections/AccessibilitySection.qml").read_text()
assert 'preference: "textScale." + modelData.role' in section
# Physical QA 2026-12-04: at 125 % the fixed 268 px column cut "Ajustes".
content = (REPO / "cortetsu/modules/settings/Content.qml").read_text()
assert "268) * Math.max(CortetsuConfig.textScale.body, CortetsuConfig.textScale.title)" in content, "the Settings column grows with its text"
# Dropdowns and sliders are SettingRows, so they keep its 64 px floor, which
# leaves room for the reset mark. This checks the source, not the geometry.
# Only a compact row (opt-in; `grouped` rows inherit it) drops to 44 px.
row = (REPO / "cortetsu/modules/settings/controls/SettingRow.qml").read_text()
assert "Math.max(root.compact ? 44 : 64," in row and "labels.implicitHeight" in row, "a setting's card has room for the reset mark"
assert "property bool compact: grouped" in row
for control in ("SettingSelectRow", "SettingSliderRow"):
    text = (REPO / f"cortetsu/modules/settings/controls/{control}.qml").read_text()
    assert "\nSettingRow {" in text, control
print("PASS: text size by role: four roles, clamped factors, one applier, defaults and Settings agree")
