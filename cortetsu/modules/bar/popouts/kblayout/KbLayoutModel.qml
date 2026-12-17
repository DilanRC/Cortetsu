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
        rules.path = "/usr/share/X11/xkb/rules/base.xml";
        configured.running = true;
    }

    function switchTo(index) {
        switcher.command = ["hyprctl", "switchxkblayout", "all", String(index)];
        switcher.running = true;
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
                devices.running = true;
            }
        }
    }

    Process {
        id: devices

        command: ["hyprctl", "-j", "devices"]
        stdout: StdioCollector {
            onStreamFinished: {
                let index = -1;
                try {
                    const kb = root.keyboardOf(JSON.parse(text));
                    if (root.tokens.length === 0 && kb?.layout)
                        root.setTokens(kb.layout);
                    index = kb?.active_layout_index ?? -1;
                } catch (e) {}
                root.activeIndex = index >= 0 ? index : -1;
                root.rebuild();
            }
        }
    }

    Process {
        id: switcher

        onRunningChanged: if (!running)
            devices.running = true
    }
}
