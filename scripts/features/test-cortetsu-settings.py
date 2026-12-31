#!/usr/bin/env python3
"""Structural contracts of Settings that running it cannot show.

What Settings does when used is checked by test-cortetsu-settings-runtime.py.
This file holds the properties of the source tree itself: that no control is
wired to a preference nothing reads, that every destination has a page, and
that SUPER+I has one owner.
"""
import re
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2]
SHELL = ROOT / "cortetsu"
SETTINGS = SHELL / "modules/settings"

sources = {path: path.read_text(encoding="utf-8") for path in SETTINGS.rglob("*.qml")}
content = sources[SETTINGS / "Content.qml"]
controller = sources[SETTINGS / "SettingsController.qml"]
host = (SHELL / "modules/SettingsHost.qml").read_text(encoding="utf-8")
legacy_panels = SHELL / "base/modules/nexus/pages"
legacy_panel_sources = "\n".join(path.read_text(encoding="utf-8") for path in legacy_panels.rglob("*.qml"))
retired_bar_preferences = (
    "bar.persistent", "bar.tray.compact", "bar.activeWindow.compact",
    "bar.scrollActions.brightness", "bar.scrollActions.workspaces", "bar.clock.showDate",
)
assert not [key for key in retired_bar_preferences if f"CortetsuConfig.{key}" in legacy_panel_sources], \
    "Retired top-bar preferences must not have Settings controls"

# Windows 11 organisation: categories hold subpages. Every subpage, and every
# category with more than one, has a page in the registry; nothing is empty.
categories = re.findall(r'(?m)^        \{ id: "([a-z]+)", title: qsTr\("([^"]+)"\)', controller)
category_ids = [item[0] for item in categories]
assert category_ids == ["home", "system", "network", "devices", "personalization", "interface", "apps",
                        "accessibility", "advanced", "about"], category_ids
subpages = re.findall(r'(?m)^            \{ id: "([a-z]+)", title: qsTr\("([^"]+)"\)', controller)
subpage_ids = [item[0] for item in subpages]
assert len(subpage_ids) == len(set(subpage_ids)) >= 20, subpage_ids
registry = (SETTINGS / "PageRegistry.qml").read_text(encoding="utf-8")
table = dict(re.findall(r'\b([a-z]+): Qt\.resolvedUrl\("pages/(\w+)\.qml"\)', registry))
registered = set(table)
assert set(subpage_ids) | {"home", "about"} <= registered, sorted(set(subpage_ids) - registered)
# Every one is a file, and every file is one: a page is compiled when visited.
assert {f"{name}.qml" for name in table.values()} == {path.name for path in (SETTINGS / "pages").glob("*.qml")}
for category, body in re.findall(r'(?ms)^        \{ id: "([a-z]+)".*?pages: \[(.*?)\] \}', controller):
    assert category in ("home", "about") or re.search(r'\{ id: "', body), f"{category} has no subpages"
# Old destinations keep leading somewhere real.
legacy = dict(re.findall(r'([a-z]+): "([a-z]+)"', re.search(r"readonly property var legacy: \(\{(.*?)\}\)", controller, re.S).group(1)))
assert set(legacy.values()) <= set(subpage_ids), legacy
# Every section is shown by some page.
used = registry + "".join(text for path, text in sources.items() if path.name != "PageRegistry.qml")
orphans = [path.stem for path in (SETTINGS / "sections").glob("*.qml") if not re.search(rf"\b{path.stem} \{{", used)]
assert not orphans, orphans
# A control must change something. A preference written from Settings needs a
# reader in the running shell: not Settings itself, not the retired settings
# panels, not the retired top bar. This is the check that would have caught
# the fourteen switches that did nothing.
RETIRED = ("/modules/settings/", "/base/modules/nexus/", "/base/modules/bar/", "/tests/")
readers = {}
for path in SHELL.rglob("*"):
    if path.suffix in (".qml", ".js") and path.is_file() and path.name != "CortetsuConfig.qml":
        relative = "/" + path.relative_to(SHELL).as_posix()
        if not any(part in relative for part in RETIRED):
            readers[relative] = path.read_text(encoding="utf-8", errors="ignore")
written = set()
for text in sources.values():
    written.update(re.findall(r"CortetsuConfig\.((?:[a-z][A-Za-z]*\.)*[a-z][A-Za-z]*) = ", text))
# The display filter is applied by its own service, which the search above reads.
assert len(written) >= 30, sorted(written)
# A key a screen may override is read through CortetsuConfig.forScreen.
unread = sorted(key for key in written if not any(f"CortetsuConfig.{key}" in text or f'CortetsuConfig.forScreen(' in text and f'"{key}")' in text
                                                  for text in readers.values()))
# The parts of the Hub reach it through one value a screen may override.
hub_parts = {f"bottomHub.segments.{part}" for part in ("mode", "apps", "tray", "status", "media")}
assert '"bottomHub.hidden")' in readers["/modules/BottomHub.qml"] and "bottomHub.segments[part]" in (SHELL / "modules/CortetsuConfig.qml").read_text()
unread = [key for key in unread if key not in hub_parts]
native_preferences = {"screenSnipSavePath": (ROOT / "cortetsu/desktop-runtime-rs/src/utilities.rs").read_text(encoding="utf-8"),
                      "gameTearing": (ROOT / "cortetsu/hardware-runtime-rs/src/gamemode.rs").read_text(encoding="utf-8")}
for key, text in native_preferences.items():
    assert f'"{key}"' in text, f"Native preference {key} has no runtime reader"
    if key in unread:
        unread.remove(key)
assert not unread, f"Settings writes preferences nothing reads: {unread}"

# The content is built only while the window is open; a page only while selected.
assert "active: false" in host and 'setSource(Qt.resolvedUrl("settings/Content.qml")' in host
assert "setSource(registry.source(pageId), {" in content
assert not re.search(r"visible: root\.(section|controller\.selectedId) ===", "\n".join(sources.values()))

# Views bind and draw. Processes belong to services, except read-only reports
# a page runs for itself: the keybind listing when Atajos opens, and
# `cortetsu doctor --json` when Diagnóstico's button is pressed (35c5bdef),
# and cortetsu-system-updates (checkupdates + yay -Qua, no root) when
# «Buscar» is pressed in Actualizar el sistema. All die with the page and
# change nothing; the update itself runs in the system unit SystemUpgrade
# starts through polkit, never in a terminal.
# UpdatesIntegrations adds the opt-in read-only Arch news helper,
# started by the same «Buscar» only while enabled (INT-DEV-04).
# WaitingAgentsGroup asks `cortetsu-waiting` how each agent is configured; its
# connect and disconnect change that file only after the confirmation.
# HooksGroup lists the user's scripts with `cortetsu-hook list`, which runs none.
# PermissionsGroup reads what the portal remembers; it changes nothing there.
with_process = sorted(path.name for path, text in sources.items() if re.search(r"\bProcess \{", text))
assert with_process == ["DiagnosticsSection.qml", "HooksGroup.qml", "PermissionsGroup.qml", "ShortcutsSection.qml", "UpdatesAdvisories.qml",
                        "UpdatesHistory.qml", "UpdatesIntegrations.qml", "UpdatesSection.qml",
                        "WaitingAgentsGroup.qml"], with_process
# History reads a local log; advisories read the helper's six-hour cache.
# Both open with the page and only read: neither runs pacman nor a terminal.
for name in ("UpdatesHistory.qml", "UpdatesAdvisories.qml"):
    text = sources[SETTINGS / f"sections/{name}"]
    assert '"cortetsu-system-update"' in text and "launchPersistent" not in text and "sudo" not in text, name
assert '"advisories", ...(refresh ? ["--refresh"] : [])' in sources[SETTINGS / "sections/UpdatesAdvisories.qml"]
updates = (SHELL / "modules/settings/sections/UpdatesSection.qml").read_text(encoding="utf-8")
assert 'command: ["cortetsu-system-updates", "--skip-repo", ...(root.aurEnabled ? [] : ["--skip-aur"])]' in updates
assert 'command: ["cortetsu-system-update", "plan"]' in updates and "running: true" not in updates
# «Actualizar todo» and «Solo repositorios» stay in Ajustes: no terminal, no
# sudo, no yay run by the shell; one pkexec through the root helper.
for word in ("launchPersistent", "terminalCommand", "sudo", '"yay', "-Syu\"", "runInTerminal"):
    assert word not in updates, word
assert "SystemUpgrade.start(true)" in updates and "SystemUpgrade.start(false)" in updates
# The helper may be installed or replaced after the shell started: opening or
# re-checking the page asks setup-state again.
upgrade = (SHELL / "services/SystemUpgrade.qml").read_text(encoding="utf-8")
assert re.search(r"function refresh\(\): void \{\s*asked = true;\s*if \(!setup\.running\)\s*setup\.running = true;", upgrade)
assert 'command: ["cortetsu-system-update", "setup-state"]' in upgrade
assert '["pkexec", helper, all ? "start-all" : "start"]' in upgrade and '["pkexec", root.helper, "cancel"]' in upgrade
assert "sudo" not in upgrade and "terminal" not in upgrade.lower().replace("never a terminal", "")
assert "Component.onCompleted: SystemUpgrade.refresh()" in updates
# The summary head is always there, also before the first check (no hidden UI).
hero = (SHELL / "modules/settings/sections/UpdatesHero.qml").read_text(encoding="utf-8")
assert "UpdatesHero {" in updates and updates.index("UpdatesHero {") < updates.index('objectName: "checkUpdates"')
assert "visible:" not in hero.split("RowLayout")[0], "the head never hides itself"
assert re.search(r"function check\(\): void \{[^}]*SystemUpgrade\.refresh\(\);", updates)
helper = (SHELL / "bin/cortetsu-system-updates").read_text(encoding="utf-8")
assert "checkupdates" in helper and "yay -Qua" in helper and "sudo" not in helper and "-Syu" not in helper
diagnostics = (SHELL / "modules/settings/sections/DiagnosticsSection.qml").read_text(encoding="utf-8")
assert 'command: ["cortetsu", "doctor", "--json"]' in diagnostics
assert "running: true" not in diagnostics, "the doctor runs on request, not when the page opens"
for path, text in sources.items():
    assert '"sh", "-c"' not in text and "execDetached" not in text, path.name
    assert not re.search(r'"#[0-9a-fA-F]{6}"', text), f"{path.name} holds a literal colour"
    assert text.count("\n") <= 400, f"{path.name} has {text.count(chr(10))} lines"

# Global first-party bindings have one canonical owner. User overrides must not
# register a second spelling of the same shortcut after that module is loaded.
base_hypr = (ROOT / "dotfiles/home/.config/hypr/hyprland/keybinds.lua").read_text(encoding="utf-8")
user_hypr = (ROOT / "config/hypr-user.lua").read_text(encoding="utf-8")
shortcuts = (SHELL / "modules/Shortcuts.qml").read_text(encoding="utf-8")
assert 'create_bind("SUPER + I", hl.dsp.global("cortetsu:settings"))' in base_hypr
assert '"SUPER + I",\n    hl.dsp.global("cortetsu:settings")' not in user_hypr
assert '"SUPER + I",\n    hl.dsp.global("cortetsu:utilities")' not in user_hypr
assert 'name: "settings"' in shortcuts

bottom_hub = (SHELL / "modules/BottomHub.qml").read_text(encoding="utf-8")
assert 'readonly property int workspaceCount: CortetsuConfig.forScreen(win.modelData, "workspacesShown")' in bottom_hub
assert "workspaceDisplayType: CortetsuConfig.bar.workspaces.displayType" in bottom_hub
hardware_telemetry = (SHELL / "modules/hardware/HardwareTelemetry.qml").read_text(encoding="utf-8")
assert "intervalMs: CortetsuConfig.dashboardResourceUpdateInterval" in hardware_telemetry
assert 'objectName: "hardwareSampleInterval"' in sources[SETTINGS / "sections/AutomationSection.qml"]
bottom_hub_view = (SHELL / "modules/CortetsuBottomHubView.qml").read_text(encoding="utf-8")
workspace_mode = (SHELL / "modules/CortetsuModeSegment.qml").read_text(encoding="utf-8")
workspace_dots = (SHELL / "modules/CortetsuWorkspaceDots.qml").read_text(encoding="utf-8")
assert "workspaceDisplayType: root.workspaceDisplayType" in bottom_hub_view
assert "displayType: root.workspaceDisplayType" in workspace_mode
assert "visible: root.displayType === 1" in workspace_dots and "workspaceDot.wsId" in workspace_dots
assert "workspaceShowAppIcons: CortetsuConfig.bar.workspaces.showAppIcons" in bottom_hub
assert "workspaceMonochromeIcons: CortetsuConfig.bar.workspaces.monochromeIcons" in bottom_hub
assert "workspaceAppIconSources: win.workspaceAppIconSources" in bottom_hub
assert "BottomHubResolver.workspaceAppIcons(" in bottom_hub
assert "visible: workspaceDot.showAppIcon" in workspace_dots
assert "layer.enabled: workspaceDot.showAppIcon && root.monochromeAppIcons" in workspace_dots
assert "colorizationColor: root.appIconTint" in workspace_dots
assert "readonly property color appIconTint: CortetsuDesign.colorWashi" in workspace_dots
tray_segment = (SHELL / "modules/CortetsuTraySegment.qml").read_text(encoding="utf-8")
assert 'trayMonochromeIcons: CortetsuConfig.bar.tray.recolour' in bottom_hub
assert "property bool trayMonochromeIcons: false" in bottom_hub_view
assert "monochromeIcons: root.trayMonochromeIcons" in bottom_hub_view
assert "layer.enabled: root.monochromeIcons" in tray_segment
assert "colorizationColor: CortetsuDesign.colorOnSurface" in tray_segment
island = (SHELL / "modules/CortetsuIsland.qml").read_text(encoding="utf-8")
# Per screen since the ADR-010 extension.
assert 'CortetsuConfig.forScreen({ name: Screen.name, model: Screen.model, serialNumber: Screen.serialNumber }, "transparencyEnabled")' in island
assert "CortetsuDesign.materialTransparencyFactor" in island
assert "CortetsuDesign.materialGroundAlpha / CortetsuDefaults.materialGroundAlpha" in island
schemes = (SHELL / "modules/launcher/services/Schemes.qml").read_text(encoding="utf-8")
app_list = (SHELL / "modules/launcher/AppList.qml").read_text(encoding="utf-8")
variants = (SHELL / "modules/launcher/services/M3Variants.qml").read_text(encoding="utf-8")
appearance = sources[SETTINGS / "sections/SchemeSection.qml"]
assert "onChosen: value => Schemes.applyVariant(value)" in appearance
assert "const valid = M3Variants.list.some(item => item.variant === value)" in schemes
assert '"cortetsu-scheme", "set", "-v", value' in schemes
assert "CortetsuColours.variant" in schemes
assert 'if (!M3Variants.variantAvailable)' in app_list
assert "if (!root.variantAvailable)" in variants
assert "readonly property bool variantAvailable: M3Variants.variantAvailable" in schemes
# The Hub anchors to the edge its preference names; the bottom is the default
# and what an unknown value falls back to (HubAnchor.js).
assert 'anchors.bottom: hubPlace.edge === "bottom"' in bottom_hub
assert 'var fallback = "bottom-center";' in (SHELL / "modules/HubAnchor.js").read_text(encoding="utf-8")
assert all("CortetsuIsland {}" in (SHELL / "modules" / filename).read_text(encoding="utf-8")
           for filename in ("CortetsuModeSegment.qml", "CortetsuAppRail.qml",
                            "CortetsuTraySegment.qml", "CortetsuStatusSegment.qml"))
power = (SHELL / "services/CortetsuPower.qml").read_text(encoding="utf-8")
assert "root.value <= 0.2" in power
battery_monitor = (SHELL / "modules/BatteryMonitor.qml").read_text(encoding="utf-8")
assert "session.hibernate()" in battery_monitor and "session.suspend()" in battery_monitor

print(f"PASS: {len(category_ids)} categories hold {len(subpage_ids)} subpages, {len(written)} preferences written by Settings "
      "all have a reader, and SUPER+I has one owner")
