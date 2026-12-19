pragma ComponentBehavior: Bound

import QtQuick
import Quickshell.Io
import "../../.."
import "../../../../services"

// Layouts de teclado de Hyprland para el popout de teclado.
// Consumidor: CortetsuKeyboardPopup. XKB admite como mucho 4 distribuciones.
Item {
    id: root

    readonly property alias visibleModel: shown
    property string activeLabel: ""
    property int activeIndex: -1

    // Tokens de layout en el orden de Hyprland y descripciones XKB por codigo.
    property var tokens: []
    property var descriptions: ({})
    property bool limitWarned: false

    visible: false

    function start() {
        // A switch whose process never started leaves nothing to confirm.
        pendingIndex = -1;
        rules.path = "/usr/share/X11/xkb/rules/base.xml";
        configured.running = true;
    }

    // The layout asked for and not yet confirmed by `hyprctl devices`; -1
    // when nothing is pending. switchxkblayout can exit 0 and still leave the
    // group where it was, so only the index read back counts.
    property int pendingIndex: -1
    // "applied", "rejected" (exit code or index differ) or "unconfirmed"
    // (the read-back was unusable) once a switch settles.
    signal switchFinished(string result)

    // True from the moment a `hyprctl devices` read is asked for until its
    // result has been handled. A read started before a switch cannot say
    // whether that switch applied, so no switch may begin while one is open.
    property bool reading: false

    function readBack() {
        reading = true;
        devices.running = true;
    }

    // Pure: what a read-back says about the switch to `pending`.
    function classify(pending, index, readable) {
        if (!readable || index < 0)
            return "unconfirmed";
        return index === pending ? "applied" : "rejected";
    }

    function switchTo(index) {
        if (switcher.running || pendingIndex >= 0 || reading)
            return;
        pendingIndex = index;
        switcher.command = ["hyprctl", "switchxkblayout", "all", String(index)];
        switcher.running = true;
    }

    function settleSwitch(result) {
        pendingIndex = -1;
        if (result === "rejected")
            CortetsuToaster.toast(qsTr("Distribución del teclado"), qsTr("Hyprland no aplicó el cambio de distribución"), "error", 2);
        else if (result === "unconfirmed")
            CortetsuToaster.toast(qsTr("Distribución del teclado"), qsTr("No se pudo comprobar que el cambio se aplicó"), "warning");
        switchFinished(result);
    }

    function labelFor(token) {
        const code = token.replace(/\(.*\)$/, "").trim();
        return code.toUpperCase() + " - " + (descriptions[code] ?? code);
    }

    // "Spanish (Latin American)" -> "Spanish (LA)"
    function shortDescription(text) {
        const m = text.match(/^(.*)\((.*)\)$/);
        if (!m)
            return text;
        const region = m[2].trim();
        return m[1].trim() + " (" + (region.split(/[,\s-]/)[0] || region).slice(0, 2).toUpperCase() + ")";
    }

    function parseDescriptions(xml) {
        const start = xml.indexOf("<layoutList>");
        const section = (start >= 0 ? xml.slice(start, xml.indexOf("</layoutList>")) : xml).replace(/<!--[\s\S]*?-->/g, "");
        const item = /<layout>\s*<configItem>\s*<name>\s*([^<]+?)\s*<\/name>(?:\s*<shortDescription>[^<]*<\/shortDescription>)?\s*<description>\s*([^<]+?)\s*<\/description>/g;
        const found = {};
        for (let m = item.exec(section); m !== null; m = item.exec(section)) {
            if (found[m[1]] === undefined)
                found[m[1]] = shortDescription(m[2]);
        }
        return found;
    }

    function setTokens(raw) {
        tokens = String(raw).split(",").map(s => s.trim()).filter(s => s.length > 0);
    }

    function keyboardOf(json) {
        const list = json?.keyboards ?? [];
        return list.find(k => k.main) ?? list[0] ?? null;
    }

    function rebuild() {
        shown.clear();
        for (let i = 0; i < tokens.length; i++) {
            if (i !== activeIndex)
                shown.append({ layoutIndex: i, label: labelFor(tokens[i]) });
        }
        activeLabel = activeIndex >= 0 && activeIndex < tokens.length ? labelFor(tokens[activeIndex]) : "";
        if (tokens.length > 4 && !limitWarned && CortetsuConfig.toastKbLimit) {
            limitWarned = true;
            CortetsuToaster.toast(qsTr("Keyboard layout limit"), qsTr("XKB supports only 4 layouts at a time"), "warning");
        }
    }

    ListModel {
        id: shown
    }

    FileView {
        id: rules

        onLoaded: {
            const found = root.parseDescriptions(text());
            if (Object.keys(found).length > 0) {
                root.descriptions = found;
                root.rebuild();
            } else if (path.endsWith("base.xml")) {
                path = "/usr/share/X11/xkb/rules/evdev.xml";
            }
        }
        onLoadFailed: if (path.endsWith("base.xml"))
            path = "/usr/share/X11/xkb/rules/evdev.xml"
    }

    Process {
        id: configured

        command: ["hyprctl", "-j", "getoption", "input:kb_layout"]
        stdout: StdioCollector {
            onStreamFinished: {
                let raw = "";
                try {
                    const json = JSON.parse(text);
                    raw = String(json?.str || json?.value || "").trim();
                } catch (e) {}
                if (raw.length > 0)
                    root.setTokens(raw);
                root.readBack();
            }
        }
    }

    Process {
        id: devices

        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                let index = -1;
                let readable = false;
                try {
                    const kb = root.keyboardOf(JSON.parse(text));
                    if (root.tokens.length === 0 && kb?.layout)
                        root.setTokens(kb.layout);
                    index = kb?.active_layout_index ?? -1;
                    readable = kb !== null;
                } catch (e) {}
                root.activeIndex = index >= 0 ? index : -1;
                root.rebuild();
                if (root.pendingIndex >= 0)
                    root.settleSwitch(root.classify(root.pendingIndex, index, readable));
                root.reading = false;
            }
        }
        onExited: root.reading = false
    }

    Process {
        id: switcher

        onExited: (exitCode, exitStatus) => {
            // exitStatus 0 is QProcess::NormalExit.
            // Whatever happened, the popup re-reads the real state. The read
            // starts after the exit, so it can never predate the change.
            root.readBack();
            if (exitCode !== 0 || exitStatus !== 0)
                root.settleSwitch("rejected");
        }
    }
}
