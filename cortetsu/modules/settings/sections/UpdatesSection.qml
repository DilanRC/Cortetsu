pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../../services"
import "../../../theme"
import "../.."
import "../controls"
import "../../../components"
import "../../../services/SystemUpgradeModel.js" as UpgradeModel

// System updates. The official repositories are read without root by
// `cortetsu-system-update plan` (name, installed and new version, download
// size) and, once scripts/install-system-updater.sh is installed, upgraded
// here: polkit authorizes, a system unit runs pacman, and this page shows
// its progress (SystemUpgrade). AUR and Flatpak are read by
// cortetsu-system-updates and still update in a terminal, as the user.
// Cortetsu never sees or stores a password.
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
    property bool hasFlatpak: false
    property date checkedAt: new Date()
    readonly property int total: repo.length + aur.length + flatpak.length
    readonly property real repoDownload: UpgradeModel.total(repo)
    property int pending: 0
    // A source that failed is not "up to date" (SYSUP-03).
    readonly property bool partial: repoError !== "" || aurError !== "" || flatpakError !== ""
    // The list under each group stays short; the terminal shows all of it.
    readonly property int shown: 8

    Component.onCompleted: SystemUpgrade.refresh()

    function check(): void {
        if (probe.running || plan.running)
            return;
        SystemUpgrade.refresh();
        root.checkState = "running";
        root.checkError = "";
        root.pending = 2;
        probe.running = true;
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
            root.aur = data.aur;
            root.flatpak = data.flatpak ?? [];
            root.flatpakError = data.flatpakError ?? "";
            root.hasFlatpak = data.hasFlatpak === true;
            root.aurError = data.aurError ?? "";
            root.hasYay = data.hasYay !== false;
            root.finishOne();
        } catch (failure) {
            root.fail(qsTr("La respuesta de la comprobación no se pudo leer"));
        }
    }

    // The update runs in a terminal and waits for a key at the end, so the
    // result stays readable; the window outlives a shell reload.
    function runInTerminal(command: string, label: string): void {
        const script = `${command}; status=$?; echo; `
            + `if [ $status -eq 0 ]; then echo "${qsTr("Actualización terminada.")}"; `
            + `else echo "${qsTr("La actualización terminó con el código")} $status."; fi; `
            + `printf "${qsTr("Pulsa Intro para cerrar")} "; read -r _`;
        CortetsuProcessLauncher.launchPersistent([
            ...CortetsuConfig.terminalCommand,
            `${Quickshell.shellDir}/assets/wrap_term_launch.sh`, "bash", "-c", script
        ], "", label);
        root.checkState = "idle";
    }

    // startup inventory: cortetsu:settings-updates (on request only)
    Process {
        id: probe
        command: ["cortetsu-system-updates", "--skip-repo"]
        stdout: StdioCollector { id: probeOutput }
        onExited: code => {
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
        function onStatusChanged(): void {
            if (SystemUpgrade.status?.state === "done" && root.checkState === "ready")
                root.check();
        }
    }

    // One row of the package table: name, installed, new, size.
    component Cells: Row {
        id: cells
        required property var texts
        property bool header: false
        readonly property var columns: [0.40, 0.22, 0.22, 0.16]
        Repeater {
            model: cells.texts
            delegate: CortetsuText {
                required property string modelData
                required property int index
                width: cells.width * cells.columns[index]
                text: modelData
                elide: Text.ElideRight
                horizontalAlignment: index === 3 ? Text.AlignRight : Text.AlignLeft
                opacity: cells.header ? 0.7 : 1
                font.weight: cells.header ? Font.DemiBold : Font.Normal
            }
        }
    }

    spacing: CortetsuDesign.spacingSection

    SettingsGroup {
        title: qsTr("Actualizar el sistema")
        icon: "system_update_alt"

        SettingActionRow {
            objectName: "checkUpdates"
            title: qsTr("Buscar actualizaciones")
            detail: root.checkState === "idle" ? qsTr("Repositorios oficiales (pacman), AUR (yay) y Flatpak; no instala nada")
                : root.checkState === "running" ? qsTr("Consultando repositorios, AUR y Flatpak…")
                : root.checkState === "error" ? root.checkError
                : root.partial && root.total === 0 ? qsTr("Alguna fuente no respondió; las demás están al día · %1").arg(Qt.formatTime(root.checkedAt, "HH:mm"))
                : root.total === 0 ? qsTr("Todo está al día · %1").arg(Qt.formatTime(root.checkedAt, "HH:mm"))
                : root.partial ? qsTr("%1 pendientes; alguna fuente no respondió · %2").arg(root.total).arg(Qt.formatTime(root.checkedAt, "HH:mm"))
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
            detail: root.hasYay
                ? qsTr("yay -Syu en una terminal: paquetes de pacman y de AUR; pide la contraseña allí")
                : qsTr("sudo pacman -Syu en una terminal (yay no está instalado, AUR no se actualiza)")
            actionLabel: qsTr("Actualizar")
            actionIcon: "system_update_alt"
            actionDisabled: root.checkState === "running"
            onActivated: root.runInTerminal(root.hasYay ? "yay -Syu" : "sudo pacman -Syu", qsTr("Actualizar el sistema"))
        }

        SettingActionRow {
            objectName: "updateRepo"
            title: qsTr("Solo repositorios oficiales")
            detail: SystemUpgrade.installed
                ? (SystemUpgrade.running ? qsTr("Actualización en curso; sigue aunque cierres Ajustes")
                    : SystemUpgrade.startState === "locked" ? qsTr("pacman está ocupado (base de datos bloqueada); inténtalo cuando termine")
                    : SystemUpgrade.startState === "denied" ? qsTr("Autorización rechazada; no se cambió nada")
                    : SystemUpgrade.startState === "failed" ? qsTr("No se pudo iniciar la actualización")
                    : qsTr("Actualización completa (pacman -Syu) aquí mismo, con progreso; nunca parcial"))
                : qsTr("sudo pacman -Syu en una terminal. Para hacerlo aquí: sudo scripts/install-system-updater.sh")
            status: SystemUpgrade.running || SystemUpgrade.startState === "starting" ? "busy"
                : ["locked", "denied", "failed"].includes(SystemUpgrade.startState) ? "error" : ""
            actionLabel: SystemUpgrade.running ? qsTr("En curso") : qsTr("Actualizar")
            actionIcon: "inventory_2"
            actionDisabled: root.checkState === "running" || SystemUpgrade.running || SystemUpgrade.startState === "starting"
            onActivated: SystemUpgrade.installed ? SystemUpgrade.start()
                : root.runInTerminal("sudo pacman -Syu", qsTr("Actualizar pacman"))
        }

        SettingActionRow {
            objectName: "updateFlatpak"
            visible: root.hasFlatpak
            title: qsTr("Solo Flatpak")
            detail: qsTr("flatpak update en una terminal; muestra la lista antes de confirmar")
            actionLabel: qsTr("Actualizar")
            actionIcon: "apps"
            actionDisabled: root.checkState === "running"
            onActivated: root.runInTerminal("flatpak update", qsTr("Actualizar Flatpak"))
        }
    }

    // Progress of the native upgrade, also after reopening Ajustes.
    SettingsGroup {
        objectName: "upgradeProgress"
        readonly property var run: SystemUpgrade.status
        visible: !!run
        title: !run ? "" : run.state === "done" ? qsTr("Actualización terminada")
            : run.state === "failed" ? qsTr("La actualización falló")
            : SystemUpgrade.stale ? qsTr("Sin noticias de la actualización")
            : qsTr("Actualizando el sistema")
        icon: !run ? "" : run.state === "done" ? "check_circle" : run.state === "failed" || SystemUpgrade.stale ? "error" : "downloading"

        ColumnLayout {
            Layout.fillWidth: true
            Layout.margins: CortetsuDesign.spacingCompact
            spacing: CortetsuDesign.spacingCompact
            visible: !!parent.run

            RowLayout {
                Layout.fillWidth: true
                CortetsuText {
                    Layout.fillWidth: true
                    readonly property var run: SystemUpgrade.status
                    text: !run ? "" : ({
                        sync: qsTr("Sincronizando las bases de datos"), resolve: qsTr("Resolviendo dependencias"),
                        download: qsTr("Descargando paquetes"), verify: qsTr("Verificando firmas e integridad"),
                        install: qsTr("Instalando paquetes"), hooks: qsTr("Ejecutando tareas posteriores"),
                        check: qsTr("Comprobando el resultado"), done: qsTr("Sistema al día"), failed: run.error
                    })[run.phase] ?? ""
                    elide: Text.ElideRight
                }
                CortetsuText {
                    objectName: "upgradePercent"
                    text: SystemUpgrade.status ? `${SystemUpgrade.status.percent} %` : ""
                }
            }

            CortetsuProgressBar {
                Layout.fillWidth: true
                value: (SystemUpgrade.status?.percent ?? 0) / 100
            }

            CortetsuText {
                Layout.fillWidth: true
                readonly property var run: SystemUpgrade.status
                text: !run ? "" : run.phase === "download"
                    ? qsTr("%1 de %2 · %3/s").arg(UpgradeModel.size(run.bytes)).arg(UpgradeModel.size(run.download)).arg(UpgradeModel.size(run.speed))
                    : run.step[1] > 0 && run.state === "running" ? qsTr("%1 de %2 · %3").arg(run.step[0]).arg(run.step[1]).arg(run.current)
                    : qsTr("%1 paquetes · %2").arg(run.packages.length).arg(UpgradeModel.size(run.download))
                elide: Text.ElideRight
                opacity: 0.8
            }

            CortetsuText {
                Layout.fillWidth: true
                visible: (SystemUpgrade.status?.reboot.length ?? 0) > 0 && SystemUpgrade.status?.state === "done"
                text: qsTr("Reinicia para usar: %1").arg((SystemUpgrade.status?.reboot ?? []).join(", "))
                wrapMode: Text.Wrap
            }

            CortetsuText {
                Layout.fillWidth: true
                visible: (SystemUpgrade.status?.pacnew.length ?? 0) > 0
                text: qsTr("Revisa estos archivos .pacnew: %1").arg((SystemUpgrade.status?.pacnew ?? []).join(", "))
                wrapMode: Text.Wrap
            }

            CortetsuText {
                Layout.fillWidth: true
                visible: SystemUpgrade.stale
                text: qsTr("El estado no cambia desde hace más de 30 s. Registro: /var/log/cortetsu-update.log")
                wrapMode: Text.Wrap
            }
        }
    }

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
            header: Cells {
                header: true
                width: repoPackages.width
                texts: [qsTr("Paquete"), qsTr("Instalada"), qsTr("Nueva"), qsTr("Tamaño")]
                bottomPadding: CortetsuDesign.spacingCompact
            }
            delegate: Cells {
                required property var modelData
                width: repoPackages.width
                texts: [modelData.name, modelData.from || "—", modelData.to, UpgradeModel.size(modelData.size)]
                topPadding: 2
                bottomPadding: 2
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
                detail: qsTr("La terminal muestra la lista completa antes de confirmar")
            }
        }
    }
}
