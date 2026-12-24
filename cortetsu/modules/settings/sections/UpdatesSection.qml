pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../../../services"
import "../../../theme"
import "../.."
import "../controls"
import "../../../components"
import "../../../services/SystemUpgradeModel.js" as UpgradeModel

// System updates. `cortetsu-system-update` (libalpm) lists the official
// repositories without root and upgrades them here through polkit and a
// system unit (SystemUpgrade); «Actualizar todo» adds the AUR (yay, built as
// the user) and Flatpak to the same run. One password, typed in Cortetsu's
// polkit agent, never a terminal; the first time it also installs the root
// part. Advisories and history follow. Cortetsu never sees a password.
ColumnLayout {
    id: root

    // idle | running | ready | error
    property string checkState: "idle"
    property string checkError: ""
    property var repo: []
    property var aur: []
    property string repoError: ""
    property string aurError: ""
    property var flatpak: []
    property string flatpakError: ""
    property bool hasYay: true
    // INT-DEV-05, opt-in: off, nothing here asks the AUR or runs yay.
    readonly property bool aurEnabled: CortetsuConfig.integrationEnabled("INT-DEV-05")
    // What was read before the switch does not count: the lists wait for a new
    // check, and one under way starts again with or without the AUR.
    onAurEnabledChanged: {
        root.aur = [];
        root.aurError = "";
        root.hasYay = true;
        if (probe.running) {
            root.probeStale = true;
            probe.running = false;
        } else if (root.checkState === "ready") {
            root.checkState = "idle";
        }
    }
    property bool probeStale: false
    property bool hasFlatpak: false
    // The finished run the lists were last refreshed for (started_ms:state).
    property string handledRun: ""
    property date checkedAt: new Date()
    readonly property int total: repo.length + aur.length + flatpak.length
    readonly property real repoDownload: UpgradeModel.total(repo)
    property int pending: 0
    // A source that failed is not "up to date" (SYSUP-03).
    readonly property bool partial: repoError !== "" || aurError !== "" || flatpakError !== ""
    // The list under each group stays short; the log of the run names all.
    readonly property int shown: 8
    readonly property string startProblem: SystemUpgrade.startState === "locked" ? qsTr("pacman está ocupado (base de datos bloqueada); inténtalo cuando termine")
        : SystemUpgrade.startState === "stale-lock" ? qsTr("La base de datos de pacman está bloqueada y ningún gestor conocido la usa; quizá se interrumpió una actualización. Comprueba que no haya pacman en marcha (pgrep -a pacman) antes de borrar /var/lib/pacman/db.lck")
        : SystemUpgrade.startState === "denied" ? qsTr("Autorización rechazada; no se cambió nada")
        : SystemUpgrade.startState === "failed" ? qsTr("No se pudo iniciar la actualización")
        : ""
    readonly property string setupNote: SystemUpgrade.ready ? ""
        : SystemUpgrade.installed ? qsTr(" · Antes actualiza el actualizador de Cortetsu, con la misma contraseña")
        : qsTr(" · La primera vez instala el actualizador de Cortetsu, con la misma contraseña")

    Component.onCompleted: SystemUpgrade.refresh()

    function check(): void {
        if (probe.running || plan.running)
            return;
        SystemUpgrade.refresh();
        root.checkState = "running";
        root.checkError = "";
        root.pending = 2;
        probe.running = true;
        integrations.refresh();
        plan.running = true;
    }

    function finishOne(): void {
        root.pending = Math.max(0, root.pending - 1);
        if (root.pending === 0 && root.checkState === "running") {
            root.checkedAt = new Date();
            root.checkState = "ready";
        }
    }

    function fail(message: string): void {
        root.checkError = message;
        root.checkState = "error";
        root.pending = Math.max(0, root.pending - 1);
    }

    function receivePlan(text: string): void {
        try {
            const data = JSON.parse(text);
            if (!Array.isArray(data?.packages) || typeof data.error !== "string")
                throw new Error("invalid");
            root.repo = data.packages.filter(p => typeof p?.name === "string");
            root.repoError = data.error;
            root.finishOne();
        } catch (failure) {
            root.fail(qsTr("La respuesta de la comprobación no se pudo leer"));
        }
    }

    function receive(text: string): void {
        try {
            const data = JSON.parse(text);
            // ARCHAUD-02: a malformed answer is an error, never "no updates".
            if (!Array.isArray(data?.repo) || !Array.isArray(data?.aur)
                    || (data.flatpak !== undefined && !Array.isArray(data.flatpak)))
                throw new Error("invalid");
            root.aur = root.aurEnabled ? data.aur : [];
            root.flatpak = data.flatpak ?? [];
            root.flatpakError = data.flatpakError ?? "";
            root.hasFlatpak = data.hasFlatpak === true;
            root.aurError = root.aurEnabled ? data.aurError ?? "" : "";
            root.hasYay = data.hasYay !== false;
            root.finishOne();
        } catch (failure) {
            root.fail(qsTr("La respuesta de la comprobación no se pudo leer"));
        }
    }

    // startup inventory: cortetsu:settings-updates (on request only)
    Process {
        id: probe
        command: ["cortetsu-system-updates", "--skip-repo", ...(root.aurEnabled ? [] : ["--skip-aur"])]
        stdout: StdioCollector { id: probeOutput }
        onExited: code => {
            if (root.probeStale) {
                root.probeStale = false;
                Qt.callLater(() => probe.running = true);
                return;
            }
            if (code === 0 && probeOutput.text.trim().length > 0)
                root.receive(probeOutput.text);
            else
                root.fail(qsTr("La comprobación terminó con el código %1").arg(code));
        }
    }

    // startup inventory: cortetsu:settings-updates-plan (on request only)
    Process {
        id: plan
        command: ["cortetsu-system-update", "plan"]
        stdout: StdioCollector { id: planOutput }
        onExited: code => {
            if (code === 0 && planOutput.text.trim().length > 0)
                root.receivePlan(planOutput.text);
            else
                root.fail(qsTr("La comprobación terminó con el código %1").arg(code));
        }
    }

    // The upgrade finished: what is pending changed.
    Connections {
        target: SystemUpgrade
        // status.json is re-read every second: act once per finished run,
        // and whenever the repositories changed, even if AUR or Flatpak
        // then failed or were cancelled.
        function onStatusChanged(): void {
            const s = SystemUpgrade.status;
            const changed = s?.steps?.repo === "done";
            const finished = s?.state === "done" || ((s?.state === "failed" || s?.state === "cancelled") && changed);
            const key = finished ? `${s.started}:${s.state}` : "";
            if (key === "" || key === root.handledRun)
                return;
            root.handledRun = key;
            history.load();
            advisories.load(false);
            if (root.checkState === "ready")
                root.check();
        }
    }

    spacing: CortetsuDesign.spacingSection

    UpdatesHero {
        Layout.fillWidth: true
        checkState: root.checkState
        partial: root.partial
        pending: root.total
        download: root.repoDownload
        checkedAt: root.checkedAt
        run: SystemUpgrade.status
    }

    SettingsGroup {
        title: qsTr("Actualizar el sistema")
        icon: "system_update_alt"

        SettingActionRow {
            objectName: "checkUpdates"
            title: qsTr("Buscar actualizaciones")
            detail: root.checkState === "idle" ? (root.aurEnabled ? qsTr("Repositorios oficiales (pacman), AUR (yay) y Flatpak; no instala nada") : qsTr("Repositorios oficiales (pacman) y Flatpak; no instala nada"))
                : root.checkState === "running" ? (root.aurEnabled ? qsTr("Consultando repositorios, AUR y Flatpak…") : qsTr("Consultando repositorios y Flatpak…"))
                : root.checkState === "error" ? root.checkError
                : root.partial && root.total === 0 ? qsTr("Alguna fuente no respondió; las demás están al día · %1").arg(Qt.formatTime(root.checkedAt, "HH:mm"))
                : root.total === 0 ? qsTr("Todo está al día · %1").arg(Qt.formatTime(root.checkedAt, "HH:mm"))
                : root.partial ? qsTr("%1 pendientes; alguna fuente no respondió · %2").arg(root.total).arg(Qt.formatTime(root.checkedAt, "HH:mm"))
                : !root.aurEnabled ? qsTr("%1 de repositorios y %2 de Flatpak pendientes · %3").arg(root.repo.length).arg(root.flatpak.length).arg(Qt.formatTime(root.checkedAt, "HH:mm"))
                : root.hasFlatpak ? qsTr("%1 de repositorios, %2 de AUR y %3 de Flatpak pendientes · %4").arg(root.repo.length).arg(root.aur.length).arg(root.flatpak.length).arg(Qt.formatTime(root.checkedAt, "HH:mm"))
                : qsTr("%1 de repositorios y %2 de AUR pendientes · %3").arg(root.repo.length).arg(root.aur.length).arg(Qt.formatTime(root.checkedAt, "HH:mm"))
            status: root.checkState === "running" ? "busy" : root.checkState === "error" || (root.checkState === "ready" && root.partial) ? "error" : ""
            statusText: root.checkState === "running" ? qsTr("Consultando…") : root.checkState === "error" ? root.checkError
                : root.checkState === "ready" && root.partial ? qsTr("Consulta incompleta") : ""
            actionLabel: root.checkState === "idle" ? qsTr("Buscar") : qsTr("Repetir")
            actionIcon: "refresh"
            actionDisabled: root.checkState === "running"
            onActivated: root.check()
        }

        SettingActionRow {
            objectName: "updateAll"
            title: qsTr("Actualizar todo")
            detail: SystemUpgrade.running ? qsTr("Actualización en curso; sigue aunque cierres Ajustes")
                : root.startProblem !== "" ? root.startProblem
                : (!root.aurEnabled ? qsTr("Repositorios (pacman) y Flatpak aquí mismo, con una sola contraseña")
                    : root.hasYay ? qsTr("Repositorios (pacman), AUR (yay) y Flatpak aquí mismo, con una sola contraseña")
                    : qsTr("Repositorios (pacman) y Flatpak aquí mismo, con una sola contraseña; yay no está instalado"))
                    + root.setupNote
            status: SystemUpgrade.running || SystemUpgrade.startState === "starting" ? "busy"
                : root.startProblem !== "" ? "error" : ""
            actionLabel: SystemUpgrade.running ? qsTr("En curso") : qsTr("Actualizar")
            actionIcon: "system_update_alt"
            actionDisabled: root.checkState === "running" || SystemUpgrade.running || SystemUpgrade.startState === "starting"
            onActivated: SystemUpgrade.start(true)
        }

        SettingActionRow {
            objectName: "updateRepo"
            title: qsTr("Solo repositorios oficiales")
            detail: qsTr("Actualización completa (pacman -Syu) con progreso; nunca parcial") + root.setupNote
            actionLabel: qsTr("Actualizar")
            actionIcon: "inventory_2"
            actionDisabled: root.checkState === "running" || SystemUpgrade.running || SystemUpgrade.startState === "starting"
            onActivated: SystemUpgrade.start(false)
        }

        SettingToggleRow {
            objectName: "aurToggle"
            title: qsTr("Incluir AUR")
            detail: qsTr("Busca y actualiza con yay los paquetes de AUR instalados; pregunta sus versiones a aur.archlinux.org")
            checked: root.aurEnabled
            onToggled: checked => CortetsuConfig.setIntegrationEnabled("INT-DEV-05", checked)
        }
    }

    // Progress of the native upgrade, also after reopening Ajustes.
    UpdatesProgress { Layout.fillWidth: true }

    // Official repositories as a table: name, installed, new, download size.
    // A ListView, so 300 pending packages cost only the visible rows.
    SettingsGroup {
        id: repoTable
        objectName: "updates-repo"
        visible: root.checkState === "ready" && (root.repo.length > 0 || root.repoError !== "")
        title: root.repo.length > 0
            ? qsTr("Repositorios oficiales · %1 paquetes · %2").arg(root.repo.length).arg(UpgradeModel.size(root.repoDownload))
            : qsTr("Repositorios oficiales")
        icon: "inventory_2"

        SettingValueRow {
            visible: root.repoError !== ""
            title: qsTr("No se pudo consultar")
            detail: root.repoError
            value: qsTr("Error")
            attention: true
        }

        ListView {
            id: repoPackages
            objectName: "repoPackages"
            visible: root.repo.length > 0
            Layout.fillWidth: true
            Layout.margins: CortetsuDesign.spacingCompact
            implicitHeight: Math.min(contentHeight, 320)
            clip: true
            boundsBehavior: Flickable.StopAtBounds
            model: root.repo
            header: UpdatesCells {
                header: true
                width: repoPackages.width
                texts: [qsTr("Paquete"), qsTr("Instalada"), qsTr("Nueva"), qsTr("Tamaño")]
                bottomPadding: CortetsuDesign.spacingCompact
            }
            delegate: UpdatesCells {
                required property var modelData
                width: repoPackages.width
                texts: [modelData.name, modelData.from || "—", modelData.to, UpgradeModel.size(modelData.size)]
                topPadding: CortetsuDesign.spacingUnit / 2
                bottomPadding: CortetsuDesign.spacingUnit / 2
            }
        }
    }

    Repeater {
        model: root.checkState === "ready" ? [
            { key: "aur", title: qsTr("AUR"), icon: "deployed_code", items: root.aur, error: root.aurError },
            { key: "flatpak", title: qsTr("Flatpak"), icon: "apps", items: root.flatpak, error: root.flatpakError }
        ].filter(group => group.items.length > 0 || group.error !== "") : []

        delegate: SettingsGroup {
            id: group
            required property var modelData
            objectName: `updates-${modelData.key}`
            title: modelData.items.length > 0 ? qsTr("%1 · %2").arg(modelData.title).arg(modelData.items.length) : modelData.title
            icon: modelData.icon

            SettingValueRow {
                visible: group.modelData.error !== ""
                title: qsTr("No se pudo consultar")
                detail: group.modelData.error
                value: qsTr("Error")
                attention: true
            }

            Repeater {
                model: group.modelData.items.slice(0, root.shown)
                delegate: SettingValueRow {
                    required property var modelData
                    title: modelData.name
                    detail: modelData.from ? qsTr("Instalada: %1").arg(modelData.from) : qsTr("Versión instalada no informada")
                    value: modelData.to
                }
            }

            SettingValueRow {
                visible: group.modelData.items.length > root.shown
                title: qsTr("y %1 más").arg(group.modelData.items.length - root.shown)
                detail: qsTr("El registro de la actualización los nombra todos")
            }
        }
    }

    UpdatesIntegrations {
        id: integrations
        Layout.fillWidth: true
    }
    UpdatesAdvisories { id: advisories; Layout.fillWidth: true }

    UpdatesHistory { id: history; Layout.fillWidth: true }
}
