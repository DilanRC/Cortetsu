from pathlib import Path
import re

root = Path(__file__).resolve().parents[2]
source = (root / 'cortetsu/modules/CortetsuHypr.qml').read_text(encoding='utf-8')
assert re.search(r'function\s+onRawEvent\s*\(\s*event\s*\)\s*:\s*void\s*\{', source), (
    'Hyprland raw-event handler is missing'
)
assert re.search(r'HyprEventPolicy\.refreshPlan\s*\(\s*name\s*,\s*selfParsed\s*\)', source), (
    'event handler does not use the event policy'
)
# Quickshell's stream applies its own v2 events; Cortetsu's fallback does not.
assert re.search(r'root\.handleEvent\s*\(\s*event\.name\s*,\s*event\.data\s*,\s*true\s*\)', source), (
    'Quickshell raw events must be handled as self-parsed'
)
assert re.search(r'onEvent:.*root\.handleEvent\s*\(\s*name\s*,\s*data\s*,\s*false\s*\)', source), (
    'fallback stream events must not be treated as self-parsed'
)
for flag, call in (
    ('refreshMonitors', 'Hyprland.refreshMonitors'),
    ('refreshWorkspaces', 'Hyprland.refreshWorkspaces'),
    ('refreshToplevels', 'root.refreshToplevelsFromEvent'),
):
    assert re.search(
        rf'if\s*\(\s*plan\.{flag}\s*\)\s*{re.escape(call)}\s*\(', source
    ), f'raw-event handler does not wire plan.{flag} to {call}'
assert not re.search(r'name\s*\.includes\s*\(\s*["\']window["\']\s*\)', source), (
    'raw-event handler still classifies title aliases through includes("window")'
)
print('PASS: raw Hyprland event handling delegates refresh decisions to the tested policy')
