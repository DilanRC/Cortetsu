#!/usr/bin/env python3
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
content = (ROOT / "cortetsu/modules/hardware/Content.qml").read_text(encoding="utf-8")
tab = (ROOT / "cortetsu/components/CortetsuTab.qml").read_text(encoding="utf-8")

assert 'import "../../components"' in content
assert "delegate: Item" in content
assert "id: tabDelegate" in content
assert "onPreviousRequested: root.selectAdjacentTab(-1)" in content
assert "onNextRequested: root.selectAdjacentTab(1)" in content
assert "required property int index" in content
assert "index: tabDelegate.index" in content
assert "focus: root.selected && !root.disabled" in tab
assert "enabled: !root.disabled" in tab
assert "activeFocusOnTab: true" in tab
assert "Keys.onSpacePressed" in tab
assert "outlined: root.activeFocus || root.selected" in tab
navigation = (ROOT / "cortetsu/modules/hardware/Navigation.js").read_text(encoding="utf-8")
pages = dict(re.findall(r"(\w+):\s*(\d+)", navigation[navigation.index("var pages"):navigation.index("};")]))
# One tab per page, up to the last registered page (Gaming). The number row
# reaches Sistema with 0; tabs after it are reached with the arrows.
assert content.count("{ label:") == max(int(v) for v in pages.values()) + 1
assert re.search(r"lastPage\s*=\s*(\d+)", navigation).group(1) == pages["system"]
assert "count: root.pageTabs.length" in content
assert 'import "Navigation.js" as HardwareNavigation' in content
assert "HardwareNavigation.pageForKey(" in content
assert "HardwareNavigation.handlesPageKey" in content
assert "HardwareNavigation.isEscape" in content
assert "Math.min(root.pageTabs.length - 1, root.currentPage + delta)" in content
assert "contentWidth: tabRow.implicitWidth" in content
assert "tabs.contentWidth - tabs.width" in content
assert "automationComponent" in content and "currentPage === 6" in content
assert "startupComponent" in content
print("PASS: Hardware tabs share selected, hover, focus and arrow-key behavior")
