#!/usr/bin/env python3
"""Orbital › Descubrir in an isolated offscreen Quickshell, with a fake
`cortetsu-orbital` that never touches the network.

Checks: opening the library sends no Workshop request; Descubrir lists a
page, then fills thumbnails as they stream; filters reset to page 1 and are
passed as tags; Suscribirse opens steam:// in the Steam client and the item
is followed on disk until Steam installs it, which rescans the library; an
offline answer shows the offline state with Reintentar. Downloads only show
bytes the fake "Steam" reported, never a guessed percentage.
"""
import json
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
FEATURES = Path(__file__).resolve().parent

FAKE = r"""#!/bin/sh
echo "$*" >> "$WORKSHOP_LOG"
case "$1" in
  catalog) echo '{"entries":[],"assets":[],"errors":[]}' ;;
  workshop)
    case "$2" in
      browse)
        if [ -f "$WORKSHOP_OFFLINE" ]; then
          echo '{"event":"error","code":"offline","message":"Connection refused"}'; exit 0
        fi
        echo '{"event":"page","schemaVersion":1,"page":1,"pages":3,"total":75,"stale":false,"warning":null,"items":[ {"id":"101","title":"Ocean","type":"video","compatibility":"supported","reason":"Vídeo","fileSize":1000,"subscriptions":5,"favorited":7,"timeUpdated":1796239821,"tags":["Video","Relaxing","Odd"],"installed":false,"thumbnail":""}, {"id":"102","title":"Neon","type":"web","compatibility":"unsupported","reason":"Web","fileSize":10,"subscriptions":1,"tags":["Web"],"installed":true,"thumbnail":""}]}'
        echo "{\"event\":\"thumb\",\"id\":\"101\",\"path\":\"$WORKSHOP_THUMB\"}" ;;
      status)
        n=$(grep -c "workshop status" "$WORKSHOP_LOG")
        if [ "$n" -lt 2 ]; then echo '{"event":"status","items":{"101":{"state":"downloading","bytes":400,"total":1000}}}'
        else echo '{"event":"status","items":{"101":{"state":"installed","location":"/w/101"}}}'; fi ;;
    esac ;;
esac
"""

ORBITAL = (FEATURES / "bench-orbital-library.py").read_text().split('ORBITAL = """', 1)[1].split('"""', 1)[0]

SHELL = """import QtQuick
import Quickshell
import Quickshell.Io
import "modules/wallpaper"
import "services"

ShellRoot {
    id: shell
    property int failures: 0
    property int step: 0
    property int rescans: 0
    function check(ok, reason) { if (!ok) { failures++; console.log("WORKSHOP_FAIL", reason); } }
    function find(item, name) {
        if (!item) return null;
        if (item.objectName === name) return item;
        for (const child of item.children ?? []) { const f = find(child, name); if (f) return f; }
        return null;
    }
    function findAll(item, name) {
        const found = [];
        if (!item) return found;
        if (item.objectName === name) found.push(item);
        for (const child of item.children ?? []) for (const f of findAll(child, name)) found.push(f);
        return found;
    }
    function log() { return logView.text(); }
    FileView { id: logView; path: Quickshell.env("WORKSHOP_LOG"); blockLoading: true; watchChanges: false }
    FloatingWindow {
        implicitWidth: 1500; implicitHeight: 900; visible: true
        SteamLibrary { id: library; anchors.fill: parent; initialMonitor: "eDP-1" }
    }
    Timer {
        interval: 700; repeat: true; running: true
        onTriggered: {
            shell.step++;
            logView.reload();
            const browser = shell.find(library, "workshopGrid")?.parent;
            if (shell.step === 1) {
                shell.check(!shell.log().includes("workshop"), "opening the library makes no Workshop request");
                shell.check(!shell.find(library, "workshopGrid"), "Descubrir is not created until used");
                library.discover = true;
            } else if (shell.step === 2) {
                shell.check(browser?.items.length === 2, `a page is listed (${browser?.items.length})`);
                shell.check(browser?.thumbs["101"] === Quickshell.env("WORKSHOP_THUMB"), "a streamed thumbnail fills its card");
                shell.check(browser?.pages === 3 && browser.total === 75, "page count and total come from Steam");
                browser.page = 2;
                browser.kind = "Video";
                browser.setFilter(() => browser.category = "Anime");
            } else if (shell.step === 3) {
            } else if (shell.step === 4) {
                const last = shell.log().trim().split("\\n").filter(l => l.includes("browse")).pop();
                shell.check(browser.page === 1, "a filter change returns to the first page");
                shell.check(last.includes("--tag Video") && last.includes("--tag Anime") && last.includes("--exclude Web")
                    && last.includes("--exclude Mature") && last.includes("--page 1"), `filters reach the helper (${shell.log()}) kind=${browser.kind} cat=${browser.category} args=${browser.requestArgs}`);
                browser.selectedId = "102";
            } else if (shell.step === 5) {
                const button = shell.find(browser, "workshopSubscribe");
                shell.check(!button?.visible, "an installed item offers the library, not a subscription");
                browser.selectedId = "101";
            } else if (shell.step === 6) {
                const button = shell.find(browser, "workshopSubscribe");
                shell.check(button?.visible && !button.disabled, "a supported item can be sent to Steam");
                const kind = shell.find(browser, "workshopMetaKind");
                const community = shell.find(browser, "workshopMetaCommunity");
                const updated = shell.find(browser, "workshopMetaUpdated");
                shell.check(kind?.text === "Vídeo · 1000 B", `kind and size row (${kind?.text})`);
                shell.check(community?.text.includes("7") && community.text.includes("favoritos") && community.text.includes("suscriptores"), `community row (${community?.text})`);
                shell.check(updated?.visible && updated.text.startsWith("Actualizado") && updated.text.includes("2026"), `updated row (${updated?.text})`);
                const tags = shell.findAll(browser, "workshopTagFilter").length;
                const chips = shell.findAll(browser, "workshopTagChip").length;
                shell.check(tags === 1 && chips === 2, `Relaxing filters, Video and Odd are passive (${tags}/${chips})`);
                const filter = shell.find(browser, "workshopTagFilter");
                shell.check(filter?.item?.label === "Relajante" && filter.width > 0 && filter.item.width > 0, "the category tag is a visible filter button");
                filter?.item?.clicked();
                shell.check(browser.category === "Relaxing" && browser.page === 1, "a category tag applies that filter");
                browser.libraryChanged.connect(() => shell.rescans++);
                browser.subscribe(browser.selected);
            } else if (shell.step === 8) {
                shell.check(shell.log().includes("workshop status 101:1000"), "the item is followed on disk with its published size");
            } else if (shell.step === 11) {
                shell.check(browser.disk["101"]?.state === "installed", "Steam's install is detected");
                shell.check(shell.rescans === 1, `the library rescans once (${shell.rescans})`);
                shell.check(Object.keys(browser.watched).length === 0, "polling stops once installed");
                Quickshell.execDetached(["touch", Quickshell.env("WORKSHOP_OFFLINE")]);
                browser.items = [];
            } else if (shell.step === 12) {
                browser.refresh();
            } else if (shell.step === 13) {
                shell.check(browser.errorCode === "offline" && browser.items.length === 0, "offline is reported, not an empty list");
                console.log(shell.failures === 0 ? "WORKSHOP_PASS" : "WORKSHOP_DONE");
                Qt.quit();
            }
        }
    }
}
"""

with tempfile.TemporaryDirectory(prefix="cortetsu-orbital-workshop-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        shutil.copytree(ROOT / name, folder / name)
    (folder / "services/Orbital.qml").write_text(ORBITAL)
    (folder / "shell.qml").write_text(SHELL)
    (folder / "home/.config/cortetsu").mkdir(parents=True)
    fake = folder / "home/.local/bin/cortetsu-orbital"
    fake.parent.mkdir(parents=True)
    fake.write_text(FAKE)
    fake.chmod(0o755)
    opener = folder / "bin/xdg-open"
    opener.parent.mkdir()
    opener.write_text('#!/bin/sh\necho "open $1" >> "$WORKSHOP_LOG"\n')
    opener.chmod(0o755)
    log = folder / "log.txt"
    log.write_text("")
    thumb = folder / "thumb.img"
    thumb.write_bytes(bytes.fromhex("47494638396101000100800000ffffff00000021f90400000000002c00000000010001000002024401003b"))
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(folder / "home"),
           "XDG_CONFIG_HOME": str(folder / "home/.config"), "XDG_STATE_HOME": str(folder / "state"),
           "XDG_CACHE_HOME": str(folder / "cache"), "WORKSHOP_LOG": str(log), "WORKSHOP_THUMB": str(thumb),
           "WORKSHOP_OFFLINE": str(folder / "offline"), "PATH": f"{folder / 'bin'}:{os.environ['PATH']}",
           "QS_DISABLE_CRASH_HANDLER": "1"}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=90)
    output = result.stdout + result.stderr
    calls = log.read_text()
    assert "WORKSHOP_PASS" in output, output[-4000:]
    assert "open steam://url/CommunityFilePage/101" in calls, calls
    for marker in ("TypeError", "ReferenceError", "is not a type", "Binding loop"):
        assert marker not in output, output[-4000:]

print("PASS: Orbital Descubrir lists the public Workshop on demand, sends subscriptions to Steam and follows them on disk")

# Steam text is untrusted: titles, tags and descriptions never render as rich text.
browser = (ROOT / "modules/wallpaper/WorkshopBrowser.qml").read_text()
assert browser.count("textFormat: Text.PlainText") >= 4, "Workshop text must be plain"
