#!/usr/bin/env python3
"""The real notification card and toast on the offscreen platform.

Checks the shared icon badge (indicator tone, vermillion when urgent), that a
long summary or message stays inside its card, and that a closed notification
fades out. These files pull in Quickshell, so qmltestrunner cannot load them.

Set CORTETSU_RENDER_DIR to keep a PNG of each card.
"""
import os
import shutil
import subprocess
import tempfile
from pathlib import Path

ROOT = Path(__file__).resolve().parents[2] / "cortetsu"
LONG = "Actualización del sistema " * 12

SHELL = """import QtQuick
import QtQuick.Window
import Quickshell
import "modules/notifications" as N
import "modules/utilities/toasts" as T
import "theme"
import "modules"

ShellRoot {
    id: root
    property int checks: 0
    property int step: 0
    property int actionsInvoked: 0
    property int pendingGrabs: 0
    readonly property string renderDir: Quickshell.env("CORTETSU_RENDER_DIR")
    function verify(value, reason) { if (!value) console.log("NOTICE_FAIL", reason); else checks++; }
    function grab(item, name) {
        if (!renderDir) return;
        pendingGrabs++;
        if (!item.grabToImage(result => {
            if (!result.saveToFile(`${renderDir}/notice-${name}.png`))
                console.log("NOTICE_FAIL capture", name);
            pendingGrabs--;
        })) {
            pendingGrabs--;
            console.log("NOTICE_FAIL grab", name);
        }
    }
    function find(item, test) {
        if (test(item)) return item;
        const kids = item.children ?? [];
        for (let i = 0; i < kids.length; ++i) { const hit = find(kids[i], test); if (hit) return hit; }
        return null;
    }
    function badge(item) { return find(item, c => c.tone !== undefined && c.icon !== undefined); }
    function fake(urgency, hints = {}, picture = "", title = "") {
        const note = Qt.createQmlObject(`import QtQuick
            QtObject {
                property bool closed: false
                property int urgency: ${urgency}
                property string summary: "%LONG%"
                property string appName: "%LONG%"
                property string timeStr: "12:04"
                property string image: ""
                property var hints: ({})
                property string body: "%LONG%"
                property var actions: []
                property bool interactionActive: false
                property int locks: 0
                function setInteracting(owner, active) { interactionActive = active; }
                function lock(item) { locks++ }
                function unlock(item) { locks-- }
                function close() { closed = true; }
            }`, root);
        note.hints = hints;
        note.image = picture;
        if (title) {
            note.summary = title;
            note.appName = "Emisor de prueba";
            note.body = "Contenido sintético";
        }
        return note;
    }

    Window {
        id: surface
        width: 1920; height: 1080; visible: true; color: CortetsuDesign.colorSumi
        Column {
            x: 16; y: 16; spacing: 16; width: 360
            N.Notification { id: normal; width: 360; modelData: root.fake(1); props: ({}); expanded: false; screenState: null }
            N.Notification { id: urgent; width: 360; modelData: root.fake(2); props: ({}); expanded: true; screenState: null }
            T.ToastItem { id: toast; toast: ({ type: 0, icon: "", title: "%LONG%", message: "%LONG%" }) }
            T.ToastItem { id: urgentToast; toast: ({ type: 2, icon: "warning", title: "Disco al 93 %", message: "" }) }
        }
        // The compact popup density (components: notifications).
        Column {
            x: 790; y: 16; spacing: 16; width: 360
            N.Notification { id: compactNormal; width: 360; modelData: root.fake(1); props: ({}); expanded: false; compact: true; screenState: null }
            N.Notification { id: compactUrgent; width: 360; modelData: root.fake(2); props: ({}); expanded: false; compact: true; screenState: null }
            N.Notification {
                id: compactMessage; width: 360; expanded: false; compact: true; props: ({}); screenState: null
                modelData: {
                    const note = root.fake(1, {category: "im.received"}, Qt.resolvedUrl("assets/texture/brushed.png"), "Mensaje compacto");
                    note.body = "Una línea\ncon un salto";
                    note.actions = [{text: "Responder", invoke: () => {}}];
                    return note;
                }
            }
        }
        Column {
            x: 405; y: 16; spacing: 16; width: 360
            N.Notification {
                id: message; width: 360; expanded: true; props: ({}); screenState: null
                modelData: {
                    const note = root.fake(1, {category: "im.received"}, "", "Mensaje de prueba");
                    note.actions = [{text: "Abrir conversación", invoke: () => root.actionsInvoked++}];
                    return note;
                }
            }
            N.Notification {
                id: transfer; width: 360; expanded: true; props: ({}); screenState: null
                modelData: root.fake(1, {category: "transfer", value: 42}, "", "Transferencia de prueba")
            }
            N.Notification {
                id: picture; width: 360; expanded: true; props: ({}); screenState: null
                modelData: root.fake(1, {}, Qt.resolvedUrl("assets/texture/brushed.png"), "Vista previa")
            }
            N.Notification {
                id: media; width: 360; expanded: true; props: ({}); screenState: null
                modelData: root.fake(1, {"desktop-entry": "qa-player"}, "", "Reproducción de prueba")
            }
        }
    }

    readonly property var steps: [
        () => normal.width > 0 && toast.width > 0,
        () => {
            verify(Qt.colorEqual(badge(normal).tone, CortetsuDesign.colorIndicator), "normal notification badge uses the indicator tone");
            verify(Qt.colorEqual(badge(urgent).tone, CortetsuDesign.colorVermillion), "urgent notification badge is vermillion");
            verify(Qt.colorEqual(badge(toast).tone, CortetsuDesign.colorIndicator), "toast badge uses the indicator tone");
            verify(Qt.colorEqual(badge(urgentToast).tone, CortetsuDesign.colorVermillion), "urgent toast badge is vermillion");
            verify(badge(toast).icon === "info", "a toast without an icon shows info");
            for (const [card, name] of [[normal, "normal"], [urgent, "urgent"], [toast, "toast"]]) {
                const text = find(card, c => c.text !== undefined && c.text.startsWith("Actualización") && c.visible);
                const end = text.mapToItem(card, text.width, 0).x;
                verify(end <= card.width, `${name}: long text ends at ${end}, card is ${card.width}`);
            }
            verify(message.kind === "message", "freedesktop IM category selects the message card");
            verify(transfer.kind === "progress" && transfer.progress === 42, "numeric hint selects determinate progress");
            verify(picture.kind === "image" && picture.showPicture, "image data selects an image card");
            // A file picture decodes off the GUI thread; an image:// provider (the
            // icon theme) must not, KIconLoader is not thread-safe.
            const photo = find(picture, item => item.objectName === "notificationPicture").children.find(item => item.sourceSize !== undefined);
            verify(photo.asynchronous === true && String(photo.source).startsWith("file://"), "a file picture loads asynchronously");
            picture.modelData.image = "image://icon/dialog-information";
            verify(photo.asynchronous === false && String(photo.source) === "image://icon/dialog-information", "an icon-theme picture loads on the GUI thread");
            picture.modelData.image = Qt.resolvedUrl("assets/texture/brushed.png");
            verify(photo.asynchronous === true && String(photo.source).startsWith("file://"), "and a file picture is asynchronous again");
            verify(media.kind === "media" && !!media.player, "desktop entry resolves the player");
            const action = find(message, node => node.label === "Abrir conversación" && node.visible);
            verify(!!action, "sender action is visible");
            if (action) action.clicked();
            verify(root.actionsInvoked === 1, "the card invokes the sender action once");
            grab(surface.contentItem, "variants");
            grab(normal, "normal"); grab(urgent, "urgent"); grab(toast, "toast"); grab(urgentToast, "toast-urgent");
            normal.modelData.close();
            return true; },
        () => {
            // Compact: two lines, nothing else until opened, hovered or focused.
            const named = (card, name) => find(card, item => item.objectName === name);
            verify(compactNormal.dense && compactNormal.height < normal.height,
                `compact is shorter (${compactNormal.height} < ${normal.height})`);
            verify(named(compactNormal, "notificationSummary").lineCount === 1, "compact title is one line");
            verify(!named(compactMessage, "notificationBody").visible, "compact hides the body row and its picture");
            const sender = named(compactMessage, "notificationSender");
            verify(sender.text === "Emisor de prueba · Una línea con un salto", `the message follows the sender on one line («${sender.text}»)`);
            verify(sender.lineCount === 1 && sender.mapToItem(compactMessage, sender.width, 0).x <= compactMessage.width, "the sender line stays inside");
            verify(!named(compactMessage, "notificationActions").visible, "compact keeps the actions until hovered");
            compactMessage.hovered = true;
            return true;
        },
        () => {
            const named = (card, name) => find(card, item => item.objectName === name);
            verify(named(compactMessage, "notificationActions").visible, "hovering shows the actions");
            verify(!compactUrgent.dense, "a critical notification is always the full card");
            compactMessage.hovered = false;
            compactMessage.forceActiveFocus();
            return true;
        },
        () => {
            const named = (card, name) => find(card, item => item.objectName === name);
            verify(named(compactMessage, "notificationActions").visible, "focusing the card shows the actions");
            find(compactMessage, node => node.label === "Responder").forceActiveFocus();
            return true;
        },
        () => {
            const named = (card, name) => find(card, item => item.objectName === name);
            verify(named(compactMessage, "notificationActions").visible && compactMessage.focusInside,
                "Tab onto an action keeps the row");
            verify(compactMessage.modelData.interactionActive, "and the popup does not expire under the keyboard");
            compactMessage.expanded = true;
            return true;
        },
        () => {
            const named = (card, name) => find(card, item => item.objectName === name);
            verify(!compactMessage.dense && named(compactMessage, "notificationBody").visible
                && named(compactMessage, "notificationPicture").visible, "opening a compact card shows the full card");
            verify(named(compactMessage, "notificationSender").text === "Emisor de prueba", "the open card has its sender line back");
            grab(surface.contentItem, "compact");
            return true;
        },
        () => normal.opacity === 0,
        () => {
            verify(normal.opacity === 0, "a closed notification fades out");
            CortetsuConfig.notificationPrivate = true;
            return true;
        },
        () => {
            verify(message.hidden && message.notificationActions.length === 0, "private mode hides the sender actions");
            verify(badge(transfer).icon === "notifications", "private badge hides content type");
            verify(picture.hidden && !picture.showPicture, "private mode hides the image");
            verify(!find(picture, item => item.objectName === "notificationBody").visible, "private mode removes the body row from layout");
            verify(!find(transfer, item => item.objectName === "notificationProgress").visible, "private mode hides progress details");
            verify(!find(media, item => item.objectName === "notificationMediaControls").visible, "private mode hides media controls");
            grab(surface.contentItem, "private");
            return true;
        },
        () => root.pendingGrabs === 0,
        () => {
            const previous = message.modelData;
            const replacement = root.fake(1, {}, "", "Otra coincidencia");
            message.modelData = replacement;
            verify(previous.locks === 0 && replacement.locks === 1,
                "reusing a card at the same index transfers its notification lock");
            return true;
        }
    ]

    Timer {
        interval: 80; repeat: true; running: true
        onTriggered: {
            if (root.step >= root.steps.length) { console.log(`NOTICE_RUNTIME_PASS ${root.checks}`); Qt.quit(); return; }
            if (root.steps[root.step]()) root.step++;
        }
    }
    Timer { interval: 10000; running: true; onTriggered: { console.log("NOTICE_FAIL timeout at", root.step); Qt.quit(); } }
}
""".replace("%LONG%", LONG)

with tempfile.TemporaryDirectory(prefix="cortetsu-notice-") as temporary:
    folder = Path(temporary)
    for name in ("modules", "components", "services", "theme", "assets", "utils"):
        if (ROOT / name).exists():
            shutil.copytree(ROOT / name, folder / name)
    (folder / "services/Players.qml").write_text("""pragma Singleton
import QtQuick
import Quickshell
Singleton {
    readonly property var list: [{ desktopEntry: "qa-player", canTogglePlaying: true,
        isPlaying: false, canGoPrevious: false, canGoNext: true }]
}
""")
    (folder / "shell.qml").write_text(SHELL)
    home = folder / "home"
    (home / ".config").mkdir(parents=True)
    env = {**os.environ, "QT_QPA_PLATFORM": "offscreen", "HOME": str(home),
           "XDG_CONFIG_HOME": str(home / ".config"), "XDG_CACHE_HOME": str(home / ".cache"),
           "XDG_STATE_HOME": str(home / ".local/state"),
           "CORTETSU_RENDER_DIR": os.environ.get("CORTETSU_RENDER_DIR", "")}
    env.pop("WAYLAND_DISPLAY", None)
    result = subprocess.run(["quickshell", "-p", str(folder / "shell.qml")], env=env,
                            capture_output=True, text=True, timeout=90)
    output = result.stdout + result.stderr
    assert "NOTICE_RUNTIME_PASS 38" in output  # 25 card checks + 13 for the compact density, output
    for marker in ("NOTICE_FAIL", "TypeError", "ReferenceError", "Binding loop", "is not a type"):
        assert marker not in output, output

print("PASS: notification and toast variants, the compact popup density, sender actions, privacy, long text and dismissal")
