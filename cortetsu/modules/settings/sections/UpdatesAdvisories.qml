pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../.."
import "../../../components"
import "../../../theme"
import "../controls"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../../services/SystemUpgradeModel.js" as UpgradeModel

// Security advisories for what is installed: Arch Linux Security Tracker
// says which issue groups affect the installed versions. Its list is the
// same for everybody; the helper keeps it six hours, so opening the page
// asks the network at most that often, «Comprobar» asks now. OSV adds a
// line per CVE only when an advisory is opened: asking it for every
// affected CVE would tell it what is installed. Both are opt-in
// (INT-DEV-07 and INT-DEV-06): off, only their switches are here.
SettingsGroup {
    id: root

    readonly property bool trackerEnabled: CortetsuConfig.integrationEnabled("INT-DEV-07")
    readonly property bool osvEnabled: CortetsuConfig.integrationEnabled("INT-DEV-06")
    property var advisories: []
    property string error: ""
    property bool stale: false
    property real checkedMs: 0
    property bool loaded: false
    property int shown: 6
    property string expanded: ""
    readonly property int fixable: advisories.filter(a => a.packages.some(p => p.upgradeable)).length

    // The reader still running was stopped by the switch: its answer is not
    // the one asked for after turning it on again.
    property bool readerStopped: false

    function load(refresh: bool): void {
        if (!trackerEnabled || reader.running)
            return;
        reader.command = ["cortetsu-system-update", "advisories", ...(refresh ? ["--refresh"] : [])];
        reader.running = true;
    }

    // OSV lines for the CVEs of one advisory, merged into the list.
    // One request at a time; an advisory opened meanwhile waits its turn.
    property var waiting: null

    function summarize(advisory: var): void {
        if (!osvEnabled)
            return;
        const missing = advisory.cves.filter(c => !c.summary).map(c => c.id);
        if (missing.length === 0)
            return;
        if (summarizer.running) {
            root.waiting = advisory;
            return;
        }
        summarizer.command = ["cortetsu-system-update", "cves", ...missing];
        summarizer.running = true;
    }

    function receiveSummaries(text: string): void {
        let found = {};
        try {
            found = JSON.parse(text).summaries ?? {};
        } catch (e) {
            return;
        }
        root.advisories = root.advisories.map(a => Object.assign({}, a, {
            cves: a.cves.map(c => c.summary || !found[c.id] ? c : Object.assign({}, c, { summary: found[c.id] }))
        }));
    }

    function receive(text: string): void {
        try {
            const data = JSON.parse(text);
            root.advisories = Array.isArray(data.advisories) ? data.advisories : [];
            root.error = data.error ?? "";
            root.stale = !!data.stale;
            root.checkedMs = Number(data.checked_ms) || 0;
        } catch (e) {
            root.error = qsTr("La respuesta no se pudo leer");
        }
        root.loaded = true;
    }

    objectName: "updatesAdvisories"
    title: qsTr("Avisos de seguridad")
    icon: "shield"
    detail: qsTr("Qué fallos conocidos afectan a las versiones que tienes instaladas")
    Component.onCompleted: load(false)
    onTrackerEnabledChanged: {
        if (trackerEnabled) {
            load(false);
            return;
        }
        root.readerStopped = reader.running;
        reader.running = false;
        root.advisories = [];
        root.error = "";
        root.stale = false;
        root.checkedMs = 0;
        root.loaded = false;
        root.expanded = "";
    }
    onOsvEnabledChanged: if (!osvEnabled) {
        root.waiting = null;
        summarizer.running = false;
        root.advisories = root.advisories.map(a => Object.assign({}, a, { cves: a.cves.map(c => Object.assign({}, c, { summary: "" })) }));
    }

    // startup inventory: cortetsu:settings-updates-cves (opening an advisory)
    Process {
        id: summarizer
        stdout: StdioCollector { id: summarizerOutput }
        onExited: code => {
            if (code === 0 && root.osvEnabled)
                root.receiveSummaries(summarizerOutput.text);
            const next = root.waiting;
            root.waiting = null;
            if (next)
                root.summarize(root.advisories.find(a => a.avg === next.avg) ?? next);
        }
    }

    // startup inventory: cortetsu:settings-updates-advisories (with the page)
    Process {
        id: reader
        stdout: StdioCollector { id: readerOutput }
        onExited: code => {
            const stopped = root.readerStopped;
            root.readerStopped = false;
            if (!root.trackerEnabled)
                return;
            if (stopped) {
                Qt.callLater(root.load, false);
            } else if (code === 0) {
                root.receive(readerOutput.text);
            } else {
                root.error = qsTr("La consulta terminó con el código %1").arg(code);
                root.loaded = true;
            }
        }
    }

    SettingToggleRow {
        objectName: "advisoriesToggle"
        title: qsTr("Consultar los avisos de Arch")
        detail: qsTr("Descarga la lista pública de security.archlinux.org, igual para todos, y la compara aquí con lo instalado")
        checked: root.trackerEnabled
        onToggled: checked => CortetsuConfig.setIntegrationEnabled("INT-DEV-07", checked)
    }

    SettingToggleRow {
        objectName: "osvToggle"
        visible: root.trackerEnabled
        title: qsTr("Resumir cada CVE con OSV")
        detail: qsTr("Al abrir un aviso pide a osv.dev el resumen de sus CVE; OSV sabe así que lo consultaste")
        checked: root.osvEnabled
        onToggled: checked => CortetsuConfig.setIntegrationEnabled("INT-DEV-06", checked)
    }

    SettingActionRow {
        objectName: "advisoriesSummary"
        visible: root.trackerEnabled
        title: !root.loaded || reader.running ? qsTr("Consultando avisos…")
            : root.error !== "" ? qsTr("No se pudieron consultar los avisos")
            : root.advisories.length === 0 ? qsTr("Ningún paquete instalado tiene avisos abiertos")
            : qsTr("%n avisos afectan a paquetes instalados", "", root.advisories.length)
        detail: root.error !== "" ? root.error
            : root.checkedMs === 0 ? ""
            : [root.fixable > 0 ? qsTr("%n se corrigen al actualizar", "", root.fixable) : "",
               new Date(root.checkedMs).toDateString() === new Date().toDateString()
                   ? qsTr("Datos de las %1").arg(Qt.formatTime(new Date(root.checkedMs), CortetsuRegional.clockPattern))
                   : qsTr("Datos del %1").arg(CortetsuRegional.formatDate(new Date(root.checkedMs), "longDay", false)),
               root.stale ? qsTr("sin conexión: datos guardados") : ""].filter(Boolean).join(" · ")
        status: reader.running ? "busy" : root.error !== "" ? "error" : ""
        actionLabel: qsTr("Comprobar")
        actionIcon: "refresh"
        actionDisabled: reader.running
        onActivated: root.load(true)
    }

    Repeater {
        model: root.advisories.slice(0, root.shown)

        delegate: ColumnLayout {
            id: advisory
            required property var modelData
            readonly property bool open: root.expanded === modelData.avg
            readonly property bool fixable: modelData.packages.some(p => p.upgradeable)
            Layout.fillWidth: true
            spacing: 0

            SettingRow {
                objectName: "advisory"
                interactive: true
                activeFocusOnTab: true
                leadingIcon: advisory.modelData.severity === "Critical" || advisory.modelData.severity === "High" ? "gpp_bad" : "gpp_maybe"
                title: qsTr("%1 · %2").arg(advisory.modelData.packages.map(p => `${p.name} ${p.installed}`).join(", "))
                    .arg(UpgradeModel.severityLabel(advisory.modelData.severity))
                detail: [UpgradeModel.advisoryType(advisory.modelData.type),
                    advisory.modelData.fixed === "" ? qsTr("sin corrección publicada")
                        : advisory.fixable ? qsTr("corregido en %1, se aplica al actualizar").arg(advisory.modelData.fixed)
                        : qsTr("corregido en %1, aún no en tus repositorios").arg(advisory.modelData.fixed)].join(" · ")
                status: advisory.modelData.severity === "Critical" ? "error" : ""
                statusText: status === "error" ? detail : ""
                Accessible.role: Accessible.Button
                Accessible.name: `${title}. ${detail}`
                Accessible.onPressAction: clicked()
                Keys.onReturnPressed: clicked()
                Keys.onSpacePressed: clicked()
                onClicked: {
                    root.expanded = advisory.open ? "" : advisory.modelData.avg;
                    if (root.expanded !== "")
                        root.summarize(advisory.modelData);
                }

                CortetsuIcon {
                    text: advisory.open ? "expand_less" : "expand_more"
                    color: CortetsuDesign.colorOnSurfaceVariant
                }
            }

            ColumnLayout {
                visible: advisory.open
                Layout.fillWidth: true
                Layout.leftMargin: CortetsuDesign.spacingSpacious
                Layout.rightMargin: CortetsuDesign.spacingCompact
                Layout.bottomMargin: CortetsuDesign.spacingCompact
                spacing: CortetsuDesign.spacingCompact

                Repeater {
                    model: advisory.open ? advisory.modelData.cves : []

                    delegate: CortetsuText {
                        required property var modelData
                        Layout.fillWidth: true
                        text: modelData.summary ? `${modelData.id}: ${modelData.summary}` : modelData.id
                        textSize: CortetsuTypography.bodySmallPx
                        wrapMode: Text.Wrap
                    }
                }

                CortetsuText {
                    Layout.fillWidth: true
                    text: qsTr("Detalle: security.archlinux.org/%1").arg(advisory.modelData.avg)
                    textSize: CortetsuTypography.bodySmallPx
                    opacity: 0.7
                }
            }
        }
    }

    SettingActionRow {
        visible: root.advisories.length > root.shown
        title: qsTr("%n avisos más", "", root.advisories.length - root.shown)
        actionLabel: qsTr("Mostrar más")
        actionIcon: "expand_more"
        onActivated: root.shown += 10
    }
}
