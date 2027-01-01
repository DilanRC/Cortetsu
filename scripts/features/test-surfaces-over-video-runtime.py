#!/usr/bin/env python3
"""Real rows on the thinnest glass, over a video that is as bad as it gets (7.2 F08).

The shared list rows, buttons, state message and Settings rows sit on a
CortetsuInkPanel held at the floor of CortetsuGlass, with nothing blurring what
is behind it. Behind, a pattern changes by frame: black, white, stripes and a
checkerboard. In ink, washi and kurogane, at 100 % and 125 % text.

How a ratio is measured, on the pixels Qt drew:

- each frame is grabbed with every text and icon shown, and again with their
  opacity at 0. The pixels that change are the ink; the same pixels of the
  second grab are its immediate ground.
- the ink of an element is its extreme colour, the changed pixel furthest
  from its own ground: in 11 px text only a few pixels carry the whole colour.
  It is held against the ground under the element at the 5th percentile of
  its ratios (so one speck of paper grain does not decide), apart for the
  darker and the lighter half (a stripe passing under a word); the worse one
  counts.
- a focus ring is what changes in a row's border band when it takes the
  keyboard, against the ground just outside that row.

Active text needs 4.5:1, icons and the ring 3:1, what is disabled 2:1. No text
may be cut on one line without a tooltip that says it whole.

    test-surfaces-over-video-runtime.py [--tree REPO] [--out DIR] [--report]
"""
from __future__ import annotations

import argparse
import concurrent.futures
import json
import shutil
import tempfile
from pathlib import Path

import settings_harness as S

THEMES = ("ink", "washi", "kurogane")
SCALES = (1.0, 1.25)
FRAMES = ("black", "white", "stripes", "checker")
FOCUS = ("row", "selected", "setting")

SHELL = r"""import QtQuick
import QtQuick.Window
import Quickshell
import "modules"
import "modules/center"
import "modules/settings/controls"
import "modules/settings/Material.js" as Material
import "components"
import "services"
import "theme"
import "theme/ThemeProfiles.js" as ThemeProfiles

ShellRoot {
    id: root
    readonly property string out: Quickshell.env("CORTETSU_RENDER_DIR")
    readonly property string theme: Quickshell.env("THEME_ID")
    readonly property var palette: CortetsuColours
    readonly property bool ready: CortetsuConfig.loaded && CortetsuThemes.reconciled
        && CortetsuDesign.materialStyle === (ThemeProfiles.tokens(theme).materialStyle ?? 0)
    readonly property var frames: ["black", "white", "stripes", "checker"]
    property string frame: "black"

    QtObject {
        id: centerDouble
        readonly property bool searching: false
        readonly property var history: ({ entries: [{ ref: { section: "home" } }], index: 0 })
        readonly property var section: ({ id: "home", title: "Inicio", ids: [] })
        readonly property bool optionsOpen: false
        function close() {}
        readonly property var page: ({ client: { stale: true, loading: false, error: null, fetchedAt: Math.floor(Date.now() / 1000) }, crumbs: [] })
        function step(by) {}
        function go(ref) {}
    }

    Window {
        id: window
        width: 960
        height: 900
        visible: true
        color: "black"

        Item {
            id: scene
            anchors.fill: parent

            Rectangle { anchors.fill: parent; color: root.frame === "black" ? "black" : "white" }
            Repeater {
                model: root.frame === "stripes" ? Math.ceil(scene.width / 16) : 0
                Rectangle { required property int index; x: index * 16; width: 8; height: scene.height; color: "black" }
            }
            Grid {
                visible: root.frame === "checker"
                columns: Math.ceil(scene.width / 24)
                Repeater {
                    model: Math.ceil(scene.width / 24) * Math.ceil(scene.height / 24)
                    Rectangle {
                        required property int index
                        width: 24; height: 24
                        color: (index % Math.ceil(scene.width / 24) + Math.floor(index / Math.ceil(scene.width / 24))) % 2 ? "black" : "white"
                    }
                }
            }

            CortetsuInkPanel {
                id: panel
                anchors.fill: parent
                // The least a ground may be: what a theme asks for never goes under it.
                groundAlpha: CortetsuGlass.floor

                // A popout's width.
                Column {
                    id: left
                    x: 20; y: 20; width: 340; spacing: 12
                    CortetsuListRow {
                        id: plainRow
                        objectName: "state:normal"
                        width: parent.width; icon: "wifi"
                        title: "Conexión inalámbrica de la habitación de atrás, la que da al patio de la señora Muñoz"
                        subtitle: "Señal débil · última conexión hace más de tres días"
                    }
                    CortetsuListRow {
                        id: chosenRow
                        objectName: "state:selected"
                        width: parent.width; icon: "bluetooth"; selected: true
                        title: "Audífonos inalámbricos de Sebastián Gutiérrez"
                        subtitle: "Conectados · batería al 82 % y cancelación activa"
                    }
                    CortetsuListRow {
                        objectName: "state:disabled"
                        width: parent.width; icon: "mic"; disabled: true
                        title: "Micrófono de la cámara, desconectado"
                        subtitle: "No está disponible en esta sesión"
                    }
                    CortetsuListRow {
                        objectName: "state:selected-disabled"
                        width: parent.width; icon: "speaker"; selected: true; disabled: true
                        title: "Salida de audio en uso"
                        subtitle: "Ya está elegida"
                    }
                    CortetsuStateMessage {
                        objectName: "state:error"
                        width: parent.width; kind: "error"
                        title: "No se pudo leer la información de los dispositivos de audio"
                        detail: "El servicio de sonido no respondió. Comprueba que esté en marcha y vuelve a intentarlo."
                        actionLabel: "Reintentar"
                    }
                    Row {
                        objectName: "state:buttons"
                        spacing: 8
                        CortetsuButton { label: "Aplicar"; icon: "check"; active: true }
                        CortetsuButton { label: "Cancelar"; icon: "close" }
                        CortetsuButton { label: "Eliminar"; icon: "delete"; danger: true }
                    }
                    Row {
                        objectName: "state:buttons-disabled"
                        spacing: 8
                        CortetsuButton { label: "En uso"; icon: "check"; active: true; disabled: true }
                        CortetsuButton { label: "Deshacer"; icon: "undo"; disabled: true }
                        CortetsuButton { label: "Borrar"; icon: "delete"; danger: true; disabled: true }
                    }
                }

                // Settings, on its own main panel.
                Rectangle {
                    x: 380; y: 12; width: 568; height: parent.height - 24
                    color: Qt.alpha(CortetsuDesign.colorTetsu, Material.panelAlpha(CortetsuDesign.lightGround))
                    Column {
                        x: 12; y: 12; width: parent.width - 24; spacing: 12
                        SettingToggleRow {
                            id: settingRow
                            objectName: "state:setting-error"
                            width: parent.width; leadingIcon: "bolt"
                            title: "Suspensión automática cuando la batería está por agotarse"
                            status: "error"
                            statusText: "No se pudo aplicar: el servicio de energía respondió con un error de autorización."
                        }
                        SettingSelectRow {
                            objectName: "state:setting-pending"
                            width: parent.width
                            title: "Perfil de energía"
                            status: "busy"; statusText: "Aplicando la configuración…"
                            options: [{ value: "a", label: "Ahorro" }, { value: "b", label: "Equilibrio" }, { value: "c", label: "Máximo" }]
                            current: "a"; pending: "b"
                        }
                        SettingSelectRow {
                            objectName: "state:setting-disabled"
                            width: parent.width; disabled: true; presentation: "dropdown"
                            title: "Animación de transición"
                            detail: "No se puede cambiar con el movimiento reducido."
                            options: [{ value: "a", label: "Deslizamiento" }, { value: "b", label: "Disolución" }]
                            current: "a"
                        }
                        SettingSelectRow {
                            objectName: "state:setting-disabled-segments"
                            width: parent.width; disabled: true
                            title: "Posición del indicador"
                            options: [{ value: "a", label: "Arriba" }, { value: "b", label: "Abajo" }]
                            current: "a"
                        }
                        SettingValueRow {
                            objectName: "state:setting-attention"
                            width: parent.width
                            title: "Estado de la sincronización de archivos"
                            value: "Atención requerida"; attention: true
                        }
                        SettingNavRow {
                            objectName: "state:setting-nav"
                            width: parent.width; icon: "security"
                            title: "Privacidad, permisos y notificaciones de las aplicaciones"
                            detail: "Cámara, micrófono, ubicación y portapapeles"
                            alertText: "Dos permisos sin revisar"
                        }
                        CenterHeader {
                            objectName: "state:stale"
                            width: parent.width
                            center: centerDouble
                        }
                    }
                }
            }
        }
    }

    function walk(item, visit) {
        visit(item);
        for (const child of item.children ?? [])
            walk(child, visit);
    }
    function inks() {
        const found = [];
        walk(panel, item => {
            if (item instanceof Text && item.visible && item.text.length > 0 && item.width > 0)
                found.push(item);
        });
        return found;
    }
    function stateOf(item) {
        for (let at = item; at; at = at.parent)
            if (String(at.objectName).startsWith("state:"))
                return String(at.objectName).slice(6);
        return "panel";
    }
    function isOff(item) {
        for (let at = item; at && at !== panel; at = at.parent)
            if (at.disabled === true || at.dimmed === true)
                return true;
        return false;
    }
    function box(item) {
        const at = item.mapToItem(scene, 0, 0);
        return [Math.floor(at.x), Math.floor(at.y), Math.ceil(item.width), Math.ceil(item.height)];
    }
    // A tooltip of the text or of whoever holds it that says it whole.
    function tooltipFor(item) {
        for (let at = item.parent; at && at !== panel; at = at.parent)
            for (const object of Array.from(at.data ?? []))
                if (object && object.wanted !== undefined && String(object.text).includes(item.text))
                    return object;
        return null;
    }
    function describe() {
        const elements = inks().map(item => {
            const cut = item.truncated && item.lineCount < 2;
            const tip = cut ? tooltipFor(item) : null;
            const tipCut = !!tip && (tip.contentItem.truncated || tip.contentItem.paintedWidth > tip.availableWidth + 1);
            return { state: stateOf(item), icon: item.iconSize !== undefined, off: isOff(item),
                text: item.text, box: box(item), cut: cut && (!tip || tipCut) };
        });
        const rings = { row: box(plainRow), selected: box(chosenRow), setting: box(settingRow) };
        for (const tip of tips)
            tip.visible = false;
        console.log("GLASS_DATA " + JSON.stringify({ elements, rings, alpha: panel.groundAlpha }));
    }

    property var queue: []
    property int step: -1
    property var hidden: []
    function advance() {
        step += 1;
        if (step >= queue.length) {
            console.log("SETTINGS_RUNTIME_PASS 1");
            Qt.quit();
            return;
        }
        const [frame, shot] = queue[step];
        root.frame = frame;
        for (const item of hidden)
            item.opacity = 1;
        hidden = [];
        scene.forceActiveFocus();
        if (shot === "bare") {
            hidden = inks();
            for (const item of hidden)
                item.opacity = 0;
        } else if (shot.startsWith("focus-")) {
            const target = { "focus-row": plainRow, "focus-selected": chosenRow, "focus-setting": settingRow }[shot];
            target.forceActiveFocus(Qt.TabFocusReason);
            if (!target.activeFocus) {
                console.log("SETTINGS_FAIL", "no focus on", shot);
                Qt.quit();
                return;
            }
        }
        settle.restart();
    }
    Timer {
        id: settle
        interval: 120
        onTriggered: scene.grabToImage(result => {
            const [frame, shot] = root.queue[root.step];
            result.saveToFile(`${root.out}/${frame}-${shot}.ppm`);
            if (shot === "shown")
                result.saveToFile(`${root.out}/${frame}.png`);
            root.advance();
        })
    }
    Timer {
        interval: 1200; running: root.ready
        onTriggered: {
            window.requestActivate();
            // Open first, measured once they are laid out.
            root.tips = root.inks().filter(item => item.truncated && item.lineCount < 2).map(item => root.tooltipFor(item)).filter(tip => tip);
            for (const tip of root.tips)
                tip.show();
            laidOut.start();
        }
    }
    property var tips: []
    Timer {
        id: laidOut
        interval: 300
        onTriggered: {
            const queue = [];
            for (const frame of root.frames)
                for (const shot of ["shown", "bare", "focus-row", "focus-selected", "focus-setting"])
                    queue.push([frame, shot]);
            root.queue = queue;
            root.describe();
            root.advance();
        }
    }
}
"""


def build(folder: Path, tree: Path) -> None:
    for name in ("modules", "components", "utils", "services", "theme", "assets"):
        shutil.copytree(tree / "cortetsu" / name, folder / name, dirs_exist_ok=True)
    for relative, text in S.STUBS.items():
        (folder / relative).write_text(text, encoding="utf-8")
    (folder / "video.qml").write_text(SHELL, encoding="utf-8")


def read_ppm(path: Path) -> tuple[int, bytes]:
    data = path.read_bytes()
    assert data[:2] == b"P6", path
    fields, at = [], 2
    while len(fields) < 3:
        while data[at] in b" \t\r\n":
            at += 1
        end = at
        while data[end] not in b" \t\r\n":
            end += 1
        fields.append(int(data[at:end]))
        at = end
    return fields[0], data[at + 1:]


LINEAR = [v / 255 / 12.92 if v / 255 <= 0.04045 else ((v / 255 + 0.055) / 1.055) ** 2.4 for v in range(256)]


def lum(pixels: bytes, at: int) -> float:
    return 0.2126 * LINEAR[pixels[at]] + 0.7152 * LINEAR[pixels[at + 1]] + 0.0722 * LINEAR[pixels[at + 2]]


def ratio(a: float, b: float) -> float:
    return (max(a, b) + 0.05) / (min(a, b) + 0.05)


def changed(a: bytes, b: bytes, at: int) -> bool:
    return max(abs(a[at] - b[at]), abs(a[at + 1] - b[at + 1]), abs(a[at + 2] - b[at + 2])) > 4


def percentile(values: list[float], share: float) -> float:
    values = sorted(values)
    return values[min(len(values) - 1, int(len(values) * share))]


def ink_ratio(width: int, shown: bytes, bare: bytes, box: list[int]) -> float | None:
    x, y, w, h = box
    height = len(shown) // 3 // width
    pairs = []
    for row in range(max(0, y), min(height, y + h)):
        for column in range(max(0, x), min(width, x + w)):
            at = (row * width + column) * 3
            if changed(shown, bare, at):
                pairs.append((lum(bare, at), lum(shown, at)))
    if len(pairs) < 8:
        return None
    middle = (min(p[0] for p in pairs) + max(p[0] for p in pairs)) / 2
    worst = []
    for half in ([p for p in pairs if p[0] <= middle], [p for p in pairs if p[0] > middle]):
        if len(half) >= len(pairs) / 20:
            ink = max(half, key=lambda pair: ratio(*pair))[1]
            worst.append(percentile([ratio(ground, ink) for ground, _ in half], 0.05))
    return min(worst)


def ring_ratio(width: int, focused: bytes, shown: bytes, box: list[int]) -> float | None:
    x, y, w, h = box
    ring = []
    for row in range(y, y + h):
        for column in range(x, x + w):
            # Only the border band: a tooltip or the text must not count.
            if min(row - y, y + h - 1 - row, column - x, x + w - 1 - column) > 2:
                continue
            at = (row * width + column) * 3
            if changed(focused, shown, at):
                ring.append(lum(focused, at))
    if len(ring) < w:
        return None
    outside = [lum(shown, (row * width + column) * 3) for row in (y - 3, y + h + 2) for column in range(x + 12, x + w - 12)]
    # The ring's own colour: its pixels furthest from what is around it.
    return min(percentile([ratio(pixel, ground) for pixel in ring], 0.75) for ground in (min(outside), max(outside)))


def measure(folder: Path, theme: str, scale: float, keep: Path | None) -> dict:
    label = f"{theme}-{int(scale * 100)}"
    out = folder / f"shots-{label}"
    out.mkdir()
    preferences = {"schema": 1, "themeId": theme, "reducedMotion": True, "transparencyEnabled": True,
                   "themePreferences": {theme: {"reducedMotion": True, "transparencyEnabled": True}},
                   "textScale": {role: scale for role in ("secondary", "body", "title", "display")}}
    log, _ = S.run(folder, "video.qml", "video", label=label, preferences=preferences,
                   scheme={"schema": 2, "themeId": theme, "name": theme, "flavour": "default",
                           "variant": "tonal-spot", "origin": "theme", "colours": {}},
                   env={"CORTETSU_RENDER_DIR": str(out), "THEME_ID": theme})
    assert "SETTINGS_RUNTIME_PASS" in log, log[-3000:]
    bad = [line for line in log.splitlines() if any(mark in line for mark in S.FAILURE_MARKERS)]
    assert not bad, "\n".join(bad[:10])
    data = json.loads(log.split("GLASS_DATA ", 1)[1].splitlines()[0])
    worst: dict[tuple[str, str], tuple[float, float, str, str]] = {}

    def note(state: str, kind: str, value: float | None, need: float, frame: str, text: str) -> None:
        assert value is not None, f"{label} {frame}: {state} {kind} «{text}» drew nothing to measure"
        key = (state, kind)
        if key not in worst or value / need < worst[key][0] / worst[key][1]:
            worst[key] = (value, need, frame, text)

    for frame in FRAMES:
        width, shown = read_ppm(out / f"{frame}-shown.ppm")
        _, bare = read_ppm(out / f"{frame}-bare.ppm")
        for element in data["elements"]:
            kind = "icon" if element["icon"] else "text"
            need = 2 if element["off"] else 3 if element["icon"] else 4.5
            note(element["state"], kind, ink_ratio(width, shown, bare, element["box"]), need, frame, element["text"])
        for name in FOCUS:
            _, focused = read_ppm(out / f"{frame}-focus-{name}.ppm")
            note(name, "focus ring", ring_ratio(width, focused, shown, data["rings"][name]), 3, frame, "")
    if keep:
        for frame in FRAMES:
            shutil.copy(out / f"{frame}.png", keep / f"{label}-{frame}.png")
    return {"label": label, "worst": worst, "alpha": data["alpha"],
            "cut": sorted({(e["state"], e["text"]) for e in data["elements"] if e["cut"]})}


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("--tree", type=Path, default=S.REPO, help="repository to draw (default: this one)")
    parser.add_argument("--out", type=Path, help="keep a PNG of each theme, scale and frame")
    parser.add_argument("--report", action="store_true", help="print every ratio and do not fail")
    args = parser.parse_args()
    if not shutil.which("quickshell"):
        print("SKIP: quickshell no está instalado")
        return 0
    if args.out:
        args.out.mkdir(parents=True, exist_ok=True)
    problems: list[str] = []
    with tempfile.TemporaryDirectory(prefix="cortetsu-video-") as temporary:
        folder = Path(temporary)
        build(folder, args.tree.resolve())
        with concurrent.futures.ProcessPoolExecutor(6) as pool:
            jobs = [pool.submit(measure, folder, theme, scale, args.out and args.out.resolve()) for theme in THEMES for scale in SCALES]
            results = [job.result() for job in jobs]
    for result in results:
        for (state, kind), (value, need, frame, text) in sorted(result["worst"].items()):
            line = f"{result['label']:13} {state:26} {kind:10} {value:5.2f}:1 (needs {need}) over {frame} {text[:40]}"
            if args.report:
                print(line)
            if value < need:
                problems.append(line)
        problems += [f"{result['label']:13} {state:26} cut with nothing that says it whole: {text}" for state, text in result["cut"]]
    if problems:
        print(f"{'REPORT' if args.report else 'FAIL'}: {len(problems)} problems\n" + "\n".join(problems))
        return 0 if args.report else 1
    measured = sum(len(result["worst"]) for result in results)
    print(f"PASS: {measured} texts, icons and focus rings readable over {len(FRAMES)} frames, {len(THEMES)} themes and {len(SCALES)} text sizes")
    return 0


if __name__ == "__main__":
    raise SystemExit(main())
