#!/usr/bin/env python3
"""Every translucent ground is blurred behind and stays readable over anything.

The floor in CortetsuGlass.qml is a promise: at that opacity the secondary
text of every theme keeps 4.5:1, and its accent and danger marks 3:1, with
black or white behind the ground. Outlines are left out: on glass they finish
an edge, and focus is drawn with the accent. The states of a control hold to it
too: selected, focused, disabled, busy, stale, failed and their combinations, in
the shared components and in the rows of Settings. Active text needs 4.5:1,
marks 3:1 and what is disabled 2:1. Every opacity and colour is read from the
component that draws it, and worked out again for each theme.
"""
import json
import re
from pathlib import Path

REPO = Path(__file__).resolve().parents[2]
QML = REPO / "cortetsu"
GLASS = (QML / "theme/CortetsuGlass.qml").read_text()
LIGHT, DARK = map(float, re.search(r"floor: CortetsuDesign\.lightGround \? ([\d.]+) : ([\d.]+)", GLASS).groups())
PROFILES = json.loads((QML / "platform-rs/templates/theme-profiles.json").read_text())
DEFAULTS = dict(re.findall(r'var (color\w+) = "(#\w{6})"', (QML / "theme/CortetsuDesignDefaults.js").read_text()))


def channels(colour: str) -> list[int]:
    return [int(colour[i:i + 2], 16) for i in (1, 3, 5)]


def luminance(values: list[float]) -> float:
    linear = [v / 255 / 12.92 if v / 255 <= 0.04045 else ((v / 255 + 0.055) / 1.055) ** 2.4 for v in values]
    return sum(w * c for w, c in zip((0.2126, 0.7152, 0.0722), linear))


def contrast(a: list[float], b: list[float]) -> float:
    high, low = sorted((luminance(a), luminance(b)), reverse=True)
    return (high + 0.05) / (low + 0.05)


ALIASES = dict(re.findall(r"var (color\w+) = (color\w+)$", (QML / "theme/CortetsuDesignDefaults.js").read_text(), re.M))
# What is written or drawn on a ground, and the ratio it needs.
NEEDS = {"colorOnSurface": 4.5, "colorOnSurfaceVariant": 4.5, "colorIndicator": 3, "colorVermillion": 3}


def token(tokens: dict, name: str) -> str:
    return tokens.get(name) or DEFAULTS.get(name) or token(tokens, ALIASES[name])




def over(colour: list[float], alpha: float, under: list[float]) -> list[float]:
    return [alpha * c + (1 - alpha) * u for c, u in zip(colour, under)]


DANGER_TEXT = float(re.search(r"dangerText: Qt\.tint\(colorVermillion, Qt\.alpha\(colorOnSurface, ([\d.]+)\)\)", (QML / "theme/CortetsuDesign.qml").read_text()).group(1))
BUTTON = (QML / "components/CortetsuButton.qml").read_text()
ROW = (QML / "components/CortetsuListRow.qml").read_text()
MESSAGE = (QML / "components/CortetsuStateMessage.qml").read_text()
SURFACE = (QML / "components/CortetsuSurface.qml").read_text()
CONTROLS = QML / "modules/settings/controls"
SETTING = (CONTROLS / "SettingRow.qml").read_text()
MATERIAL = (QML / "modules/settings/Material.js").read_text()


def read(text: str, pattern: str) -> str:
    """A value of a real component, so that changing it there is judged here."""
    found = re.search(pattern, text, re.S)
    assert found, f"the component no longer reads as {pattern}"
    return found[1] if found.lastindex == 1 else found.groups()


def number(text: str, pattern: str) -> float:
    return float(read(text, pattern))


TOKEN = r"CortetsuDesign\.(\w+)"
# The three places where a row picks its colour by selection: icon, title, subtitle.
ROW_ICON, ROW_TITLE, ROW_SUBTITLE = re.findall(rf"color: root\.selected\s*\? {TOKEN}\s*: (?:root\.disabled\s*\? \S+\s*: )?{TOKEN}", ROW)
ROW_ICON_OFF = re.search(rf"color: root\.selected\s*\? \S+\s*: root\.disabled\s*\? {TOKEN}\s*: {TOKEN}", ROW)
ROW_ACTIVE = read(ROW, rf"activeColor: Qt\.alpha\({TOKEN}, ([\d.]+)\)")
ROW_HOVER = read(ROW, rf"hoverColor: Qt\.alpha\({TOKEN}, ([\d.]+)\)")
ICON_BOX = read(ROW, rf"baseColor: root\.selected\s*\? Qt\.alpha\({TOKEN}, ([\d.]+)\)\s*: Qt\.alpha\({TOKEN}, ([\d.]+)\)\s*outlined: false")
ROW_BAR = read(ROW, rf"visible: root\.selected\s*width: 2.*?color: {TOKEN}\s*opacity: ([\d.]+)")
ROW_RING = read(ROW, rf"outlineColor: root\.activeFocus\s*\? Qt\.alpha\({TOKEN}, ([\d.]+)\)")
ROW_OFF = number(ROW, r"opacity: disabled \? ([\d.]+)")
PRESSED = number(SURFACE, r"Qt\.darker\(active \? activeColor : hoverColor, ([\d.]+)\)")
PRESSABLE_ACTIVE = read(SURFACE, rf"activeColor: danger \? {TOKEN} : {TOKEN}")
RING = read(SURFACE, rf"outlineColor: focused \? {TOKEN}")
BUTTON_DANGER = read(BUTTON, rf"baseColor: root\.danger\s*\? Qt\.alpha\({TOKEN}, ([\d.]+)\)")
BUTTON_BASE = read(BUTTON, rf"baseColor:.*?: Qt\.alpha\({TOKEN}, ([\d.]+)\)\s*(?:activeColor|hoverColor)")
BUTTON_HOVER_DANGER = read(BUTTON, rf"hoverColor: root\.danger\s*\? Qt\.alpha\({TOKEN}, ([\d.]+)\)")
BUTTON_HOVER = read(BUTTON, rf"hoverColor:.*?: {TOKEN}\s*outlined")
BUTTON_ACTIVE_TEXT, BUTTON_TEXT = read(BUTTON, rf"color: root\.danger\s*\? CortetsuDesign\.dangerText\s*: (?:root\.held\s*\? \S+\s*: )?root\.active\s*\? {TOKEN}\s*: {TOKEN}")
# An active button that is off may wear a pair of its own; without one it keeps
# the accent, dimmed, and is judged as that.
HELD_TEXT = re.search(rf"color: root\.danger\s*\? CortetsuDesign\.dangerText\s*: root\.held\s*\? {TOKEN}", BUTTON)
HELD_FILL = re.search(rf"root\.held \? {TOKEN} : CortetsuDesign\.colorIndigo", BUTTON)
BUTTON_OFF = number(BUTTON, r"opacity: disabled \? ([\d.]+)")
# StateMessage: its mark (error, other), title and detail.
MARK_ERROR, MARK = read(MESSAGE, rf'color: root\.kind === "error" \? {TOKEN} : {TOKEN}')
TITLE = read(MESSAGE, rf"text: root\.title\s*textSize: \S+\s*color: {TOKEN}")
DETAIL = read(MESSAGE, rf"text: root\.detail\s*textSize: \S+\s*color: {TOKEN}")
# Settings: the window, its panel, the card of a row and what the row draws.
PANEL = read((QML / "modules/settings/Content.qml").read_text(), rf"color: Qt\.alpha\({TOKEN}, Material\.panelAlpha")
CARD = read((CONTROLS / "SettingsCard.qml").read_text(), rf"baseColor: Qt\.alpha\({TOKEN}, Material\.groupAlpha")
PANEL_ALPHA = read(MATERIAL, r"panelAlpha\(lightGround\) \{\s*return lightGround \? ([\d.]+) : ([\d.]+)")
GROUP_ALPHA = read(MATERIAL, r"groupAlpha\(lightGround\) \{\s*return lightGround \? ([\d.]+) : ([\d.]+)")
SETTING_OFF = number(SETTING, r"opacity: root\.dimmed\b[^\n]*\? ([\d.]+)")
# A control that is off inside a row that is off is dimmed once, not twice.
ONCE = bool(re.search(r"opacity: root\.dimmed && !\w+\.off \? ", SETTING))
SETTING_RING = read(SETTING, rf"border\.color: Qt\.alpha\({TOKEN}, ([\d.]+)\)")
SETTING_HOVER = read(SETTING, rf"color: {TOKEN}\s*opacity: root\.hovered \? ([\d.]+)")
PROPERTY_TITLE, SETTING_TITLE = read(SETTING, rf"color: root\.propertyStyle \? {TOKEN} : {TOKEN}")
SETTING_DETAIL = read(SETTING, rf'color: root\.status === "error"\s*\? CortetsuDesign\.dangerText\s*: {TOKEN}')
SELECT = (CONTROLS / "SettingSelect.qml").read_text()
SEGMENTED = (CONTROLS / "SettingSegmented.qml").read_text()
# The chevron of a dropdown, and the ink it takes while off.
CHEVRON = re.search(rf'text: "expand_more"\s*iconSize: \d+\s*color: (?:root\.disabled \? {TOKEN} : )?{TOKEN}', SELECT).groups()
CONTROL_OFF = {
    "dropdown": number(SELECT, r"opacity: root\.disabled \? ([\d.]+)"),
    "segments": number(SEGMENTED, r"opacity: root\.disabled \? ([\d.]+)"),
    "button": BUTTON_OFF,
}
SELECT_BASE = read(SELECT, rf"baseColor: Qt\.alpha\({TOKEN}, ([\d.]+)\)")
TRACK = read(SEGMENTED, rf"color: Qt\.alpha\({TOKEN}, ([\d.]+)\)\s*border\.width: root\.activeFocus")
SEGMENT_ON = read(SEGMENTED, rf"color: segment\.selected\s*\? Qt\.alpha\({TOKEN}, ([\d.]+)\)")
SEGMENT_ON_TEXT, SEGMENT_TEXT = read(SEGMENTED, rf"color: segment\.selected \? {TOKEN} : {TOKEN}")
VALUE_ATTENTION = read((CONTROLS / "SettingValueRow.qml").read_text(), rf"color: root\.attention \? CortetsuDesign\.dangerText : {TOKEN}")
NAV_VALUE = read((CONTROLS / "SettingNavRow.qml").read_text(), rf"color: root\.alertText\.length > 0 \? CortetsuDesign\.dangerText : {TOKEN}")
SAVE = (CONTROLS / "SaveIndicator.qml").read_text()
SAVE_MARK, SAVE_QUIET = read(SAVE, rf"color: root\.failed \? {TOKEN} : {TOKEN}")
# What is old says so in the warning tone: a Center reading and the ports list.
STALE = read((QML / "modules/center/CenterHeader.qml").read_text(), rf"root\.client\.error\) \? {TOKEN}")
STALE_PORTS = read((QML / "modules/hardware/PortsPanel.qml").read_text(), rf"se muestra la anterior\.\"\)\s*color: {TOKEN}")


def darker(colour: list[float], factor: float) -> list[float]:
    return [c / factor for c in colour]


def states(tokens: dict, under: list[float], thin: float) -> dict[str, tuple[float, float]]:
    """What a component says with colour, over a ground: its ratio and the one it needs.

    `thin` is what CortetsuSurface multiplies every fill by: the material's
    transparency factor, or 1 with transparent surfaces off.
    """
    def colour(name: str) -> list[float]:
        if name == "dangerText":
            return over(colour("colorOnSurface"), DANGER_TEXT, colour("colorVermillion"))
        return channels(token(tokens, name))

    def fill(spec: tuple[str, str], below: list[float], fade: float = 1, surface: float = thin) -> list[float]:
        return over(colour(spec[0]), float(spec[1]) * surface * fade, below)

    def ink(name: str, ground: list[float], fade: float = 1) -> float:
        return contrast(over(colour(name), fade, ground), ground)

    result: dict[str, tuple[float, float]] = {}

    def text(what: str, name: str, ground: list[float]) -> None:
        result[what] = (ink(name, ground), 4.5)

    def mark(what: str, name: str, ground: list[float], fade: float = 1) -> None:
        result[what] = (ink(name, ground, fade), 3)

    def off(what: str, name: str, ground: list[float], fade: float) -> None:
        # Disabled is exempt from 4.5:1, but it still has to be there to read.
        result[what] = (ink(name, ground, fade), 2)

    # List rows.
    hovered = fill(ROW_HOVER, under)
    selected = fill(ROW_ACTIVE, under)
    pressed = over(darker(colour(ROW_ACTIVE[0]), PRESSED), float(ROW_ACTIVE[1]) * thin, under)
    for what, ground, choice in (("row", under, 1), ("hovered row", hovered, 1), ("selected row", selected, 0), ("pressed row", pressed, 0)):
        text(f"{what}, title", ROW_TITLE[choice], ground)
        text(f"{what}, subtitle", ROW_SUBTITLE[choice], ground)
    mark("row icon", ROW_ICON[1], fill(ICON_BOX[2:], under))
    mark("selected row icon", ROW_ICON[0], fill(ICON_BOX[:2], selected))
    mark("selected row bar", ROW_BAR[0], selected, float(ROW_BAR[1]))
    off("disabled row icon", ROW_ICON_OFF[1] if ROW_ICON_OFF else ROW_ICON[1], fill(ICON_BOX[2:], under, ROW_OFF), ROW_OFF)
    off("selected, disabled row icon", ROW_ICON[0], fill(ICON_BOX[:2], fill(ROW_ACTIVE, under, ROW_OFF), ROW_OFF), ROW_OFF)
    result["selected row, focus ring"] = (contrast(over(colour(ROW_RING[0]), float(ROW_RING[1]), under), under), 3)
    for what, ground, choice in (("disabled row", under, 1), ("selected, disabled row", fill(ROW_ACTIVE, under, ROW_OFF), 0)):
        off(f"{what}, title", ROW_TITLE[choice], ground, ROW_OFF)
        off(f"{what}, subtitle", ROW_SUBTITLE[choice], ground, ROW_OFF)

    # Buttons.
    active_fill = (PRESSABLE_ACTIVE[1], "1")
    for what, spec, name in (("button", BUTTON_BASE, BUTTON_TEXT), ("hovered button", (BUTTON_HOVER, "1"), BUTTON_TEXT),
                             ("active button", active_fill, BUTTON_ACTIVE_TEXT), ("danger button", BUTTON_DANGER, "dangerText"),
                             ("hovered danger button", BUTTON_HOVER_DANGER, "dangerText")):
        text(what, name, fill(spec, under))
    held_fill = (HELD_FILL[1], "1") if HELD_FILL else active_fill
    for what, spec, name in (("disabled button", BUTTON_BASE, BUTTON_TEXT),
                             ("disabled active button", held_fill, HELD_TEXT[1] if HELD_TEXT else BUTTON_ACTIVE_TEXT),
                             ("disabled danger button", BUTTON_DANGER, "dangerText")):
        off(what, name, fill(spec, under, BUTTON_OFF), BUTTON_OFF)
    mark("button focus ring", RING, under)

    # The message of an empty, loading or failed list.
    text("state title", TITLE, under)
    text("state detail", DETAIL, under)
    mark("state mark", MARK, under)
    mark("state error mark", MARK_ERROR, under)

    # Stale readings.
    text("stale reading", STALE, under)
    text("stale ports", STALE_PORTS, under)
    return result


def settings_states(tokens: dict, window: list[float], thin: float) -> dict[str, tuple[float, float]]:
    """The rows of Settings, on their own stack: window, panel, card."""
    def colour(name: str) -> list[float]:
        if name == "dangerText":
            return over(colour("colorOnSurface"), DANGER_TEXT, colour("colorVermillion"))
        return channels(token(tokens, name))

    light = luminance(colour("colorSurface")) >= 0.18
    panel = over(colour(PANEL), float(PANEL_ALPHA[0 if light else 1]), window)
    card = over(colour(CARD), float(GROUP_ALPHA[0 if light else 1]) * thin, panel)
    hovered = over(colour(SETTING_HOVER[0]), float(SETTING_HOVER[1]), card)
    result: dict[str, tuple[float, float]] = {}

    def check(what: str, name: str, ground: list[float], need: float, fade: float = 1) -> None:
        result[what] = (contrast(over(colour(name), fade, ground), ground), need)

    for state, ground in (("setting", card), ("hovered setting", hovered)):
        for what, name in (("title", SETTING_TITLE), ("fact label", PROPERTY_TITLE), ("detail or busy text", SETTING_DETAIL),
                           ("error text", "dangerText"), ("value", VALUE_ATTENTION), ("attention value", "dangerText"), ("way in", NAV_VALUE)):
            check(f"{state}, {what}", name, ground, 4.5)
    for what, name in (("title", SETTING_TITLE), ("detail", SETTING_DETAIL), ("value", VALUE_ATTENTION)):
        check(f"disabled setting, {what}", name, card, 2, SETTING_OFF)
    result["setting focus ring"] = (contrast(over(colour(SETTING_RING[0]), float(SETTING_RING[1]), card), card), 3)
    check("save indicator text", SAVE_QUIET, panel, 4.5)
    check("save failure text", "dangerText", panel, 4.5)
    check("save failure mark", SAVE_MARK, panel, 3)

    # The controls on the right of a row, at rest, waiting and off.
    drop = over(colour(SELECT_BASE[0]), float(SELECT_BASE[1]) * thin, card)
    track = over(colour(TRACK[0]), float(TRACK[1]), card)
    chosen = over(colour(SEGMENT_ON[0]), float(SEGMENT_ON[1]), track)
    check("dropdown value, also while busy", "colorOnSurface", drop, 4.5)
    check("segment, also while waiting", SEGMENT_TEXT, track, 4.5)
    check("chosen segment", SEGMENT_ON_TEXT, chosen, 4.5)
    for what, name, fill_name, alpha in (("dropdown", "colorOnSurface", SELECT_BASE[0], float(SELECT_BASE[1]) * thin),
                                         ("segments", SEGMENT_TEXT, TRACK[0], float(TRACK[1])),
                                         ("button", BUTTON_TEXT, BUTTON_BASE[0], float(BUTTON_BASE[1]) * thin)):
        own = CONTROL_OFF[what]
        fade = own if ONCE else own * SETTING_OFF
        check(f"disabled {what} in a disabled setting", name, over(colour(fill_name), alpha * fade, card), 2, fade)
        if what == "dropdown":
            check("disabled dropdown chevron", CHEVRON[0] or CHEVRON[1], over(colour(fill_name), alpha * fade, card), 2, fade)
    return result


CLEAR = float(re.search(r"clearFloor: ([\d.]+)", GLASS).group(1))
DEFAULT_THIN = float(re.search(r"var materialTransparencyFactor = ([\d.]+)", (QML / "theme/CortetsuDesignDefaults.js").read_text()).group(1))
assert len(PROFILES) == 16
failures: list[tuple[str, float, str]] = []
for name, tokens in PROFILES.items():
    ground = channels(token(tokens, "colorSumi"))
    floor = LIGHT if luminance(ground) > 0.5 else DARK
    # Blurred glass, glass without its blur, and the opaque ground.
    for opacity in (floor, CLEAR, 1):
        for behind in (0, 255):
            under = [opacity * g + (1 - opacity) * behind for g in ground]
            for what, need in NEEDS.items():
                ratio = contrast(channels(token(tokens, what)), under)
                assert ratio >= need, f"{name}: {what} is {ratio:.2f}:1 at {opacity} over {behind}"
            thin = tokens.get("materialTransparencyFactor", DEFAULT_THIN)
            for factor in (1, thin):
                for what, (ratio, need) in (states(tokens, under, factor) | settings_states(tokens, under, factor)).items():
                    if ratio < need:
                        failures.append((what, ratio / need, f"{name}: {what} is {ratio:.2f}:1 (needs {need}) at {opacity} over {behind}, fills at {factor}"))

# One line per state, its worst case, so a run says everything that is short.
worst: dict[str, tuple[float, str]] = {}
for what, share, line in failures:
    if what not in worst or share < worst[what][0]:
        worst[what] = (share, line)
assert not worst, f"{len(failures)} combinations short of contrast:\n" + "\n".join(line for _, line in sorted(worst.values()))

# Every window that can hold a ground asks for the blur, and only there: a
# whole-layer rule would blur the full screen on each frame of what is below.
for path in ("components/containers/StyledWindow.qml", "modules/BottomHub.qml", "modules/screenshare/ScreenSharePicker.qml"):
    assert "BackgroundEffect.blurRegion: GlassRegion" in (QML / path).read_text(), path
# A destroyed ground leaves its area with nothing to measure until it goes.
region = (QML / "components/containers/GlassRegion.qml").read_text()
assert "modelData?.radius" in region and "modelData.radius" not in region, "a destroyed ground is read"
rules = (REPO / "dotfiles/home/.config/hypr/hyprland/rules.lua").read_text()
assert not re.search(r'namespace = "cortetsu-[^\n]*blur', rules), "a layer rule blurs a whole Cortetsu window"
for path in ("components/CortetsuInkPanel.qml", "modules/CortetsuIsland.qml"):
    source = (QML / path).read_text()
    assert "CortetsuGlass.add(root)" in source and "CortetsuGlass.remove(root)" in source, path
print(f"PASS: {len(PROFILES)} themes readable at {DARK} and {LIGHT} over black and white")
