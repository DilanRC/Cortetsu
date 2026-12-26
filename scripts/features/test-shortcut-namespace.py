"""The shell's own keys reach it through its global shortcuts.

A bind that runs `cortetsu shell ipc` or `qs ipc` starts a program to tell the
shell what the compositor can tell it at once: 30 to 90 ms in which what is
typed goes to the window underneath. The same for QML that calls itself.
"""
import re
from pathlib import Path

repo = Path(__file__).resolve().parents[2]
shortcut = (repo / "cortetsu/components/misc/CustomShortcut.qml").read_text(encoding="utf-8")
binds = {path.name: path.read_text(encoding="utf-8")
         for path in (repo / "config/hypr-user.lua", repo / "dotfiles/home/.config/hypr/hyprland/keybinds.lua")}

assert 'appid: "cortetsu"' in shortcut
assert 'appid: "caelestia"' not in shortcut
for name, text in binds.items():
    assert 'hl.dsp.global("caelestia:' not in text, name
    assert 'hl.dsp.global("cortetsu:' in text, name
    for command in re.findall(r"hl\.dsp\.exec_cmd\(\s*(\"[^\"]*\"|\[\[.*?\]\])", text, re.S):
        # hyprpicker's notice comes after the colour is chosen: nobody waits for it.
        if "hyprpicker" in command:
            continue
        assert not re.search(r"\bipc\b|cortetsu (emoji -p|screenshot)|hyprctl dispatch", command), f"{name}: {command}"

globals_ = {match for text in binds.values() for match in re.findall(r'global\("cortetsu:(\w+)"\)', text)}
qml = "\n".join(path.read_text(encoding="utf-8") for path in (repo / "cortetsu").rglob("*.qml") if "target" not in path.parts)
declared = set(re.findall(r'(?:name|shortcutName):\s*"(\w+)"', qml))
assert not globals_ - declared, f"keys with no shortcut in the shell: {sorted(globals_ - declared)}"

for path in (repo / "cortetsu/modules").rglob("*.qml"):
    assert not re.search(r'execDetached\(\["qs"', path.read_text(encoding="utf-8")), f"{path} starts qs to call itself"

print("PASS: the shell's keys reach it directly, in the Cortetsu namespace")
