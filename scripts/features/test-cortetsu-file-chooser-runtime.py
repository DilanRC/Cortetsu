#!/usr/bin/env python3
"""The portal file chooser dialog on the offscreen platform, in a temporary tree.

FileChooserDialog gets the request lines cortetsu-file-chooser would send and
reports what goes back in `done`. Everything it lists lives in a temporary
HOME (no player, notifications, battery or ImageMagick needed): folders first,
filters by glob and by mime (from a fixture database), a type-ahead jump, Enter
and Backspace, Tab order, multiple selection, folder mode, a save with the stem
of the name selected and the overwrite confirmation, saveFiles, the recent
files, the empty, denied and missing states, the path field, hidden files, a
bounded image preview and a layout that stays inside 1280x720 and 853x480
(1280x720 at scale 1.5).

Set CORTETSU_RENDER_DIR to keep a PNG of each state in every theme.
"""
import json
import os
import shutil
import struct
import subprocess
import tempfile
import zlib
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
RENDER_DIR = os.environ.get("CORTETSU_RENDER_DIR", "")


def png(path: Path, width=96, height=64):
    rows = b"".join(b"\x00" + b"".join(bytes([x * 255 // width, y * 255 // height, 150]) for x in range(width))
                    for y in range(height))

    def chunk(kind, data):
        body = kind + data
        return struct.pack(">I", len(data)) + body + struct.pack(">I", zlib.crc32(body))

    path.write_bytes(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", width, height, 8, 2, 0, 0, 0))
                     + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))


SHELL = """import QtQuick
import QtQuick.Window
import QtTest
import Quickshell
import "modules/filechooser" as Chooser
import "theme"
import "theme/ThemeProfiles.js" as ThemeProfiles

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    property var answers: []
    readonly property string home: Quickshell.env("T_HOME")
    readonly property string docs: home + "/Documentos"
    readonly property string renderDir: Quickshell.env("CORTETSU_RENDER_DIR")
    property int shots: 0
    function verify(value, reason) { if (!value) console.log("CHOOSER_FAIL", reason); else checks++; }
    function find(item, test) {
        if (test(item)) return item;
        for (const kid of item.children ?? []) { const hit = find(kid, test); if (hit) return hit; }
        return null;
    }
    function named(name) { return find(dlg, c => c.objectName === name); }
    function names() { const out = []; for (let i = 0; i < dlg.count; i++) out.push(dlg.entry(i).name); return out; }
    function req(o) {
        return Object.assign({ token: "t", method: "open", appId: "org.example.App", title: "", acceptLabel: "", modal: true,
            multiple: false, directory: false, filters: [], currentFilter: -1, choices: [], currentName: "",
            currentFolder: docs, currentFile: "", files: [] }, o);
    }
    function last() { return answers[answers.length - 1]; }
    // Shots are taken one theme at a time: grabToImage renders on the next
    // frame, so the tokens must stay put until its callback. The step runner
    // does not advance while any are pending.
    property var queued: []
    property bool shooting: false
    function grab(name) {
        if (!renderDir) return;
        for (const theme of ThemeProfiles.ids) queued.push({ theme, name });
    }
    function shoot() {
        if (shooting || queued.length === 0) return;
        shooting = true;
        const job = queued.shift();
        CortetsuDesign.themeTokens = ThemeProfiles.tokens(job.theme);
        settle.job = job;
        settle.restart();
    }
    Timer {
        id: settle
        interval: 450
        property var job: null
        onTriggered: dlg.grabToImage(r => {
            r.saveToFile(`${root.renderDir}/${job.theme}/file-chooser-${job.name}.png`);
            if (root.queued.length === 0) CortetsuDesign.themeTokens = ({});
            root.shooting = false;
            root.shots++;
        });
    }
    function inside(item, box) {
        const p = item.mapToItem(box, 0, 0);
        return p.x >= -0.5 && p.y >= -0.5 && p.x + item.width <= box.width + 0.5 && p.y + item.height <= box.height + 0.5;
    }
    function overlaps(a, b) {
        const p = a.mapToItem(dlg, 0, 0), q = b.mapToItem(dlg, 0, 0);
        return p.x < q.x + b.width - 0.5 && q.x < p.x + a.width - 0.5 && p.y < q.y + b.height - 0.5 && q.y < p.y + a.height - 0.5;
    }
    function focusName() {
        const f = window.activeFocusItem;
        return f?.objectName || f?.Accessible?.name || "";
    }

    Window {
        id: window
        width: 1280; height: 720; visible: true; color: CortetsuDesign.colorSumi
        Chooser.FileChooserDialog {
            id: dlg
            anchors.centerIn: parent
            width: Math.min(implicitWidth, parent.width - 48)
            height: Math.min(implicitHeight, parent.height - 48)
            home: root.home
            configHome: root.home + "/.config"
            dataHome: root.home + "/.local/share"
            mountsPath: root.home + "/mounts"
            mimeGlobsPath: root.home + "/globs2"
            focus: true
            onFinished: answer => root.answers = root.answers.concat([answer])
        }
    }
    TestEvent { id: events }
    function key(k, mods) { events.keyClick(k, mods ?? Qt.NoModifier, dlg); }
    function type(text) { for (const c of text) events.keyClick(Qt["Key_" + c.toUpperCase()], Qt.NoModifier, dlg); }
    function open(o) { dlg.request = req(o); return true; }
    function ready() { return dlg.access === "ready" && dlg.count >= 0 && !!window.activeFocusItem; }

    readonly property var steps: [
        () => window.active,
        // 1. Open with filters: folders first, the first filter applies, mime resolves.
        () => open({ title: "Subir foto", appId: "org.mozilla.firefox", filters: [
            { name: "Texto", patterns: [{ kind: "glob", value: "*.txt" }] },
            { name: "Imágenes", patterns: [{ kind: "mime", value: "image/*" }, { kind: "glob", value: "*.gif" }] }],
            currentFilter: 0 }),
        () => dlg.access === "ready" && dlg.count === 4 && dlg.folder === docs,
        () => { verify(names().join() === "cerrada,sub,vacia,informe.txt", `folders first, *.txt only: ${names()}`);
                verify(names().indexOf("notas.md") < 0 && names().indexOf("foto.png") < 0, "the Texto filter hides md and png");
                verify(named("heading").text === "Subir foto" && named("caller").text === "org.mozilla.firefox", "title and caller shown");
                verify(dlg.cursor === 0, `cursor on the first entry ${dlg.cursor}`);
                const first = names()[0];
                const label = find(named("files"), c => c.text === first && c.visible);
                verify(label && label.width > 20 && label.contentWidth > 0, `the row paints the name "${first}"`);
                grab("open"); return true; },
        () => { dlg.filterIndex = 1; return true; },
        () => dlg.count === 4 && names().indexOf("foto.png") >= 0,
        () => { verify(names().indexOf("informe.txt") < 0 && names().indexOf("foto.png") >= 0, `the mime filter resolves image/* to png: ${names()}`);
                dlg.filterIndex = 0; return true; },
        () => names().indexOf("informe.txt") >= 0 && names().indexOf("foto.png") < 0,
        // Type-ahead, Enter on a folder, Backspace back.
        () => { type("s"); return true; },
        () => { verify(dlg.entry(dlg.cursor)?.name === "sub", `typing s jumps to sub: ${dlg.entry(dlg.cursor)?.name} search=${dlg.search} cursor=${dlg.cursor}`); key(Qt.Key_Return); return true; },
        () => dlg.folder === docs + "/sub" && dlg.access === "ready",
        () => { verify(dlg.count === 0 || names().join() === "a.txt", `inside sub: ${names()}`); key(Qt.Key_Backspace); return true; },
        () => dlg.folder === docs && dlg.count === 4,
        () => { verify(dlg.entry(dlg.cursor)?.name === "sub", `going up keeps the cursor on the folder we left: ${dlg.entry(dlg.cursor)?.name}`);
                type("inf"); return true; },
        () => dlg.entry(dlg.cursor)?.name === "informe.txt",
        // Tab order: list -> filter -> cancel -> accept -> places -> list.
        () => { key(Qt.Key_Tab); return true; },
        () => { verify(focusName() === "filter" || window.activeFocusItem === named("filter"), `Tab from the list reaches the filter: ${focusName()}`);
                key(Qt.Key_Right); return true; },
        () => { verify(dlg.filterIndex === 1, "Right on the filter cycles"); key(Qt.Key_Left); return true; },
        () => { verify(dlg.filterIndex === 0, "Left cycles back"); return true; },
        () => dlg.access === "ready" && names().indexOf("informe.txt") >= 0 && names().indexOf("foto.png") < 0,
        () => { named("files").forceActiveFocus(); dlg.search = ""; type("inf"); return true; },
        () => dlg.entry(dlg.cursor)?.name === "informe.txt" && dlg.canAccept,
        () => { named("filter").forceActiveFocus(); key(Qt.Key_Tab); return true; },
        () => { verify(window.activeFocusItem === named("cancel"), "Tab reaches Cancelar"); key(Qt.Key_Tab); return true; },
        () => { verify(window.activeFocusItem === named("accept"), "Tab reaches Abrir"); key(Qt.Key_Tab); return true; },
        () => { verify(named("places").activeFocus, "Tab wraps to the places"); key(Qt.Key_Backtab); return true; },
        () => { verify(window.activeFocusItem === named("accept"), "Shift+Tab goes back"); named("files").forceActiveFocus(); return true; },
        // Enter accepts the file under the cursor and reports the filter.
        () => { key(Qt.Key_Return); return true; },
        () => answers.length === 1,
        () => { verify(last().accept === true && last().paths.length === 1 && last().paths[0] === docs + "/informe.txt" && last().filter === 0,
                       `Enter opens: ${JSON.stringify(last())}`); return true; },
        // 2. Escape cancels.
        () => open({}),
        () => dlg.access === "ready" && dlg.count > 0,
        () => { key(Qt.Key_Escape); return true; },
        () => answers.length === 2,
        () => { verify(last().accept === false, "Escape cancels"); return true; },
        // 3. Multiple selection with Space and Ctrl+A.
        () => open({ multiple: true }),
        () => dlg.access === "ready" && dlg.count === 6,
        () => { key(Qt.Key_Down); key(Qt.Key_Down); key(Qt.Key_Down); key(Qt.Key_Space); return true; },
        () => dlg.selectedCount === 1,
        () => { key(Qt.Key_Down); key(Qt.Key_Space); return true; },
        () => { verify(dlg.selectedCount === 2 && named("selectionCount").text.indexOf("2") >= 0, `Space selects: ${dlg.selectedCount}`);
                key(Qt.Key_A, Qt.ControlModifier); return true; },
        () => { verify(dlg.selectedCount === 3, `Ctrl+A selects every visible file (foto, informe, notas): ${dlg.selectedCount}`); return true; },
        () => { named("accept").clicked(); return true; },
        () => answers.length === 3,
        () => { verify(last().accept && last().paths.length === 3, `multiple returns every selected path: ${JSON.stringify(last().paths)}`); return true; },
        // 4. Folder mode lists only folders and returns the one shown.
        () => open({ directory: true, title: "Elegir carpeta" }),
        () => dlg.access === "ready" && dlg.count > 0,
        () => { verify(names().join() === "cerrada,sub,vacia", `only folders: ${names()}`);
                key(Qt.Key_Down); key(Qt.Key_Return); return true; },
        () => dlg.folder === docs + "/sub",
        () => { named("accept").clicked(); return true; },
        () => answers.length === 4,
        () => { verify(last().paths[0] === docs + "/sub", `folder mode returns the folder: ${JSON.stringify(last())}`); return true; },
        // 5. Save: the stem is selected, an existing name asks before replacing.
        () => open({ method: "save", currentName: "informe.txt", acceptLabel: "Guardar",
                     choices: [{ id: "enc", label: "Codificación", options: [{ id: "u8", label: "UTF-8" }, { id: "l1", label: "Latin-1" }], initial: "u8" },
                               { id: "bom", label: "Con BOM", options: [], initial: "false" }] }),
        () => dlg.access === "ready" && named("name").text === "informe.txt" && named("name").activeFocus,
        () => { verify(named("name").selectedText === "informe", `only the stem is selected: "${named("name").selectedText}"`);
                grab("save"); return true; },
        () => { key(Qt.Key_Return); return true; },
        () => dlg.confirmPath === docs + "/informe.txt",
        () => { verify(named("confirm").visible && window.activeFocusItem === named("keep"), `the overwrite question is up with the safe button focused: ${focusName()}`);
                grab("confirm"); return true; },
        () => { key(Qt.Key_Escape); return true; },
        () => dlg.confirmPath === "" && answers.length === 4,
        () => { key(Qt.Key_Return); return true; },
        () => dlg.confirmPath !== "",
        () => { key(Qt.Key_Tab); return true; },
        () => { verify(window.activeFocusItem === named("replace"), "Tab reaches Reemplazar"); key(Qt.Key_Return); return true; },
        () => answers.length === 5,
        () => { verify(last().accept && last().paths[0] === docs + "/informe.txt" && last().choices.enc === "u8" && last().choices.bom === "false",
                       `replacing answers with the path and the choices: ${JSON.stringify(last())}`); return true; },
        () => open({ method: "save", currentName: "informe.txt", choices: [{ id: "bom", label: "Con BOM", options: [], initial: "false" }] }),
        () => dlg.access === "ready" && named("name").activeFocus,
        () => { named("name").text = "nuevo.txt"; key(Qt.Key_Return); return true; },
        () => answers.length === 6,
        () => { verify(last().paths[0] === docs + "/nuevo.txt", "a free name saves without asking"); return true; },
        () => open({ method: "save", currentName: "x" }),
        () => dlg.access === "ready" && named("name").activeFocus,
        () => { named("name").text = "a/b"; key(Qt.Key_Return); return true; },
        () => dlg.notice.length > 0,
        () => { verify(answers.length === 6 && named("notice").visible, "an invalid name is refused with a message"); return true; },
        // 6. saveFiles: folders only, the folder comes back.
        () => open({ method: "saveFiles", files: ["a.png", "b.png", "c.png", "d.png"] }),
        () => dlg.access === "ready" && dlg.count > 0,
        () => { verify(names().indexOf("informe.txt") < 0 && named("saveList").text.indexOf("y 2 más") >= 0, `saveFiles shows folders and the names to save: ${named("saveList").text}`);
                key(Qt.Key_Down); key(Qt.Key_Return); return true; },
        () => dlg.access === "ready" && dlg.folder !== docs,
        () => { dlg.accept(); return true; },
        () => answers.length === 7,
        () => { verify(last().accept && last().paths.length === 1, "saveFiles returns the folder"); return true; },
        // 7. Recent files: bounded, filtered, and a deleted one is refused.
        () => open({}),
        () => dlg.access === "ready" && dlg.places.length > 0 && dlg.recentEntries.length > 0,
        () => { verify(dlg.places.map(p => p.label).join() === "Inicio,Recientes,Escritorio,Documentos,Descargas,Imágenes,Música,Vídeos,USB",
                       `places: ${dlg.places.map(p => p.label)}`); dlg.openPlace(dlg.places[1]); return true; },
        () => dlg.recent && dlg.count === 3,
        () => { verify(names().join() === "foto.png,informe.txt,fantasma.txt", `recent files, newest first: ${names()}`);
                grab("recent"); return true; },
        () => { dlg.activate(2); return true; },
        () => dlg.notice.length > 0,
        () => { verify(answers.length === 7 && dlg.notice.indexOf("fantasma.txt") >= 0, `a deleted recent file is refused: ${dlg.notice}`); return true; },
        // 8. States.
        () => { dlg.go(docs + "/vacia"); return true; },
        () => dlg.access === "ready" && dlg.count === 0,
        () => { verify(named("state").visible, "an empty folder says so"); grab("empty"); return true; },
        () => { dlg.go(docs + "/no-existe"); return true; },
        () => dlg.access === "missing",
        () => { verify(named("state").visible, "a missing folder says so"); key(Qt.Key_Backspace); return true; },
        () => dlg.folder === docs,
        () => { if (Quickshell.env("T_ROOT") === "1") return true; dlg.go(docs + "/cerrada"); return true; },
        () => Quickshell.env("T_ROOT") === "1" || dlg.access === "denied",
        () => { if (Quickshell.env("T_ROOT") !== "1") { verify(named("state").visible, "an unreadable folder says so"); grab("denied"); } return true; },
        // As root (the CI container) nothing was entered: stay in docs.
        () => { if (Quickshell.env("T_ROOT") !== "1") key(Qt.Key_Backspace); return true; },
        () => dlg.folder === docs,
        // A suggested folder that is gone falls back to home.
        () => open({ currentFolder: home + "/borrada" }),
        () => dlg.access === "ready" && dlg.folder === home,
        () => { verify(true, "missing start folder falls back to home"); return true; },
        // 9. Path field, hidden files.
        () => open({}),
        () => dlg.access === "ready" && dlg.count > 0,
        () => { key(Qt.Key_L, Qt.ControlModifier); return true; },
        () => { verify(dlg.pathEditing && window.activeFocusItem === named("pathField"), "Ctrl+L opens the path field");
                named("pathField").text = "~/Documentos/sub"; key(Qt.Key_Return); return true; },
        () => dlg.folder === docs + "/sub" && !dlg.pathEditing,
        () => { key(Qt.Key_Slash); return true; },
        () => { verify(dlg.pathEditing && named("pathField").text === "/", "typing / opens the path field"); key(Qt.Key_Escape); return true; },
        () => { verify(!dlg.pathEditing && answers.length === 7, "Escape closes the path field first"); dlg.go(docs); return true; },
        () => dlg.folder === docs && dlg.count === 6,
        () => { verify(names().indexOf(".oculto") < 0, "hidden files are off"); key(Qt.Key_H, Qt.ControlModifier); return true; },
        () => dlg.showHidden && names().indexOf(".oculto") >= 0,
        () => { verify(true, "Ctrl+H shows hidden files"); key(Qt.Key_H, Qt.ControlModifier); return true; },
        // 10. Image preview: bounded decode.
        () => dlg.showHidden === false && dlg.count === 6,
        () => { type("foto"); return true; },
        () => dlg.entry(dlg.cursor)?.name === "foto.png" && named("preview").visible,
        () => { const image = find(named("preview"), c => c.sourceSize !== undefined && c.asynchronous !== undefined);
                verify(image && image.asynchronous && image.sourceSize.width <= 440 && image.sourceSize.height <= 440 && !image.cache,
                       `the preview decodes asynchronously at a bounded size: ${image?.sourceSize}`);
                return image.status === Image.Ready; },
        () => { grab("preview"); return true; },
        // 11. Layout at 1280x720 and 1280x720 at scale 1.5 (853x480).
        () => open({ method: "save", currentName: "informe.txt", filters: [{ name: "Texto", patterns: [{ kind: "glob", value: "*.txt" }] }, { name: "Todos", patterns: [{ kind: "glob", value: "*" }] }],
                     choices: [{ id: "enc", label: "Codificación", options: [{ id: "u8", label: "UTF-8" }], initial: "u8" }] }),
        () => dlg.access === "ready",
        () => { for (const size of [[1280, 720], [853, 480]]) { window.width = size[0]; window.height = size[1]; }
                return true; },
        () => dlg.width <= 853 - 48 + 1 && dlg.access === "ready",
        () => { const box = dlg;
                for (const id of ["accept", "cancel", "name", "filter", "files"]) {
                    const item = named(id);
                    verify(item && item.visible && inside(item, box), `${id} stays inside the dialog at ${window.width}x${window.height}`);
                }
                verify(!overlaps(named("accept"), named("files")) && !overlaps(named("name"), named("files")), "footer and list do not overlap");
                verify(named("files").height >= 120, `the list keeps room: ${named("files").height}`);
                verify(dlg.height <= window.height - 47, `the dialog fits the screen: ${dlg.height}`);
                grab("small"); return true; },
        // 12. Accessible names on the controls that take focus.
        () => { for (const id of ["accept", "cancel", "name", "filter", "files", "places"]) {
                    const item = named(id);
                    verify(item && (item.Accessible.name || "").length > 0, `${id} has an accessible name`);
                }
                return true; },
        () => renderDir === "" || (queued.length === 0 && !shooting)
    ]

    Timer {
        interval: 60; repeat: true; running: true
        onTriggered: {
            if (root.step >= root.steps.length) {
                console.log(`CHOOSER_RUNTIME_PASS ${root.checks}`);
                Qt.quit();
                return;
            }
            root.shoot();
            if (root.shooting || root.queued.length > 0) return;
            if (root.steps[root.step]())
                root.step++;
        }
    }
    Timer { interval: 45000; running: true; onTriggered: { console.log("CHOOSER_FAIL timeout at step", root.step, "access", dlg.access, "folder", dlg.folder, "count", dlg.count, "names", root.names(), "notice", dlg.notice, "fi", dlg.filterIndex, "globs", dlg.globs, "mime", JSON.stringify(dlg.mimeMap), "needs", dlg.needsMime, "focus", root.focusName()); Qt.quit(); } }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-file-chooser-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        if (ROOT / name).exists():
            shutil.copytree(ROOT / name, folder / name)
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    docs = home / "Documentos"
    for sub in ("sub", "vacia", "cerrada"):
        (docs / sub).mkdir(parents=True)
    (docs / "informe.txt").write_text("hola")
    (docs / "notas.md").write_text("# notas")
    (docs / ".oculto").write_text("")
    (docs / "sub" / "a.txt").write_text("a")
    png(docs / "foto.png")
    for name in ("Descargas", "Imágenes", "Música", "Vídeos", "Escritorio"):
        (home / name).mkdir()
    (home / ".config").mkdir()
    (home / ".config/user-dirs.dirs").write_text("\n".join([
        '# user dirs', 'XDG_DESKTOP_DIR="$HOME/Escritorio"', 'XDG_DOCUMENTS_DIR="$HOME/Documentos"',
        'XDG_DOWNLOAD_DIR="$HOME/Descargas"', 'XDG_MUSIC_DIR="$HOME/Música"',
        'XDG_PICTURES_DIR="$HOME/Imágenes"', 'XDG_VIDEOS_DIR="$HOME/Vídeos"', ""]))
    (home / ".local/share").mkdir(parents=True)
    (home / ".local/share/recently-used.xbel").write_text(f"""<?xml version="1.0" encoding="UTF-8"?>
<xbel version="1.0"><bookmark href="file://{docs}/informe.txt" added="2026-12-01T10:00:00Z" modified="2026-12-02T10:00:00Z"/>
<bookmark href="file://{docs}/foto.png" added="2026-12-01T10:00:00Z" modified="2026-12-03T10:00:00Z"/>
<bookmark href="file://{docs}/fantasma.txt" added="2026-11-01T10:00:00Z" modified="2026-11-02T10:00:00Z"/>
<bookmark href="https://example.org/x" modified="2026-12-04T10:00:00Z"/></xbel>""")
    (home / "mounts").write_text("proc /proc proc rw 0 0\n/dev/sdb1 /run/media/dilan/USB vfat rw 0 0\n")
    (home / "globs2").write_text("# fixture\n50:image/png:*.png\n50:image/jpeg:*.jpg\n50:image/jpeg:*.jpeg\n50:text/plain:*.txt\n")
    is_root = os.geteuid() == 0
    if not is_root:
        (docs / "cerrada").chmod(0)
    env = {**os.environ, "QT_QPA_PLATFORM": os.environ.get("CORTETSU_TEST_QPA", "offscreen"), "HOME": str(home),
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_CACHE_HOME": str(home / ".cache"),
           "XDG_STATE_HOME": str(home / ".local/state"), "XDG_DATA_HOME": str(home / ".local/share"),
           "T_HOME": str(home), "T_ROOT": "1" if is_root else "0", "CORTETSU_RENDER_DIR": RENDER_DIR}
    env.pop("WAYLAND_DISPLAY", None)
    if RENDER_DIR:
        for theme in json.loads((ROOT / "theme/ThemePalettes.json").read_text()):
            Path(RENDER_DIR, theme).mkdir(parents=True, exist_ok=True)
    try:
        result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                                capture_output=True, text=True, timeout=120)
    finally:
        if not is_root:
            (docs / "cerrada").chmod(0o755)
    output = result.stdout + result.stderr
    assert "CHOOSER_RUNTIME_PASS" in output, output
    for marker in ("CHOOSER_FAIL", "TypeError", "ReferenceError", "Binding loop", "Unable to assign", "is not a type"):
        assert marker not in output, output

print("PASS: the file chooser opens, filters, selects, saves with an overwrite question, lists recents and keeps its layout")
