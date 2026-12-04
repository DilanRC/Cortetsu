#!/usr/bin/env python3
"""Static contract gate for the shared Launcher/Wallpaper apply lifecycle."""
from pathlib import Path

from settings_sources import pages_text

ROOT = Path(__file__).resolve().parents[2]
service = (ROOT / "cortetsu/modules/CortetsuWallpapers.qml").read_text(encoding="utf-8")
manager = (ROOT / "cortetsu/modules/wallpaper/Content.qml").read_text(encoding="utf-8")
launcher = (ROOT / "cortetsu/modules/launcher/Content.qml").read_text(encoding="utf-8")
launcher_host = (ROOT / "cortetsu/modules/LauncherHost.qml").read_text(encoding="utf-8")
wallpaper_list = (ROOT / "cortetsu/modules/launcher/WallpaperList.qml").read_text(encoding="utf-8")
wallpaper_item = (ROOT / "cortetsu/modules/launcher/WallpaperItem.qml").read_text(encoding="utf-8")


def function_body(source: str, name: str) -> str:
    start = source.index(f"function {name}")
    end = source.find("\n    function ", start + 1)
    return source[start:] if end < 0 else source[start:end]


apply_body = function_body(service, "apply")
read_body = function_body(service, "readActual")
complete_body = function_body(service, "completeApply")
fail_body = function_body(service, "failApply")
request_start = launcher.index("function requestWallpaper")
request_body = launcher[request_start:launcher.index("\n    implicitWidth", request_start)]

assert "function apply(path: string): bool" in service
assert "readonly property bool applying: pendingApplyPath.length > 0" in service
assert "property int applyGeneration: 0" in service
assert 'readonly property string applyStatus: applying' in service
assert 'readonly property string applyStatusPath: applying ? pendingApplyPath : lastApplyPath' in service
assert "signal wallpaperApplySucceeded(string path, int generation)" in service
assert "signal wallpaperApplyFailed(string path, int generation)" in service
assert 'property string applyError: ""' in service
assert "applyTimeout" in service and "cortetsu-wallpaper-select" in apply_body
assert "applySucceeded = false;" in apply_body
assert "lastApplyPath = target;" in apply_body
assert "if (CortetsuConfig.smartScheme)" in read_body
assert 'paletteApply.command = ["cortetsu-apply-wallpaper-colors", next];' in read_body
assert "root.completeApply(next, generation)" in read_body
assert "wallpaperApplySucceeded(path, generation)" in complete_body
assert "applySucceeded = true;" in complete_body
assert "lastApplyPath = path;" in complete_body
assert "lastApplyPath = next;" in read_body
assert "wallpaperApplyFailed(path, generation)" in fail_body
assert "applyError = detail;" in fail_body
assert "applySucceeded = false;" in fail_body
assert "lastApplyPath = path;" in fail_body
assert "actualCurrent = next" in read_body
assert "function completeApply(path: string, generation: int): void" in service
assert "paletteApply.requestGeneration !== root.applyGeneration" in service
assert 'root.failApply(detail || qsTr("No se pudo aplicar el esquema dinámico"))' in service

assert "function requestWallpaper(path: string): void" in launcher
assert "CortetsuWallpapers.applying" in request_body
assert "CortetsuWallpapers.apply(target)" in request_body
accepted_body = request_body[request_body.index("if (CortetsuWallpapers.apply(target))"):]
assert "root.screenState.launcher = false" not in accepted_body
assert "root.requestWallpaper(currentItem.modelData.path)" in launcher
assert "CortetsuWallpapers.setWallpaper" not in launcher
assert "onWallpaperApplySucceeded" in launcher
assert "root.screenState.launcher = false" in launcher[launcher.index("onWallpaperApplySucceeded"):]

assert "required property var applyOwner" in wallpaper_item
assert "disabled: CortetsuWallpapers.applying" in wallpaper_item
assert "root.applyOwner.requestWallpaper(root.modelData.path)" in wallpaper_item
assert "applyOwner: root.content" in wallpaper_list
assert "panels: null" in launcher_host
assert "property var panels: null" in wallpaper_list
assert "panels?.bar?.implicitWidth ?? 0" in wallpaper_list
assert "const popouts = panels?.popouts" in wallpaper_list
assert "panels?.utilities?.implicitWidth ?? 0" in wallpaper_list
assert "import Quickshell" in wallpaper_item
assert "PathView.view?.moving ?? false" in wallpaper_item

assert "readonly property bool applying: CortetsuWallpapers.applying" in manager
assert "readonly property string applyStatus: CortetsuWallpapers.applyStatus" in manager
assert 'applyStatus === "applying"' in manager
assert 'applyStatus === "failed"' in manager
# The manager applies through applyStatic(), which also hands a monitor back from
# Orbital; the service apply() must still be reached with the chosen path.
assert "function apply(): void { applyStatic(currentPath, screen?.name ?? \"\"); }" in manager
assert "CortetsuWallpapers.apply(path)" in function_body(manager, "applyStatic")
assert "CortetsuWallpapers.applyRandom()" in manager
assert "id: applyTimeout" not in manager
assert "onWallpaperApplySucceeded" in manager and "onWallpaperApplyFailed" in manager

settings = pages_text()
# How Settings shows each state is checked by running it
# (test-cortetsu-settings-runtime.py); here, only that it reads the shared one.
assert "CortetsuWallpapers.applyStatus" in settings
assert "CortetsuWallpapers.applyStatusPath" in settings

print("test-cortetsu-launcher-wallpaper-apply: OK")
