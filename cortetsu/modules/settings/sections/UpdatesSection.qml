pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../../services"
import "../../../theme"
import "../.."
import "../controls"

// System updates: what pacman and the AUR have pending, read without root
// (cortetsu-system-updates), and one button that updates everything in a
// terminal, where yay or pacman show the transaction and ask for the
// password themselves. Cortetsu never sees or stores that password.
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
    // A source that failed is not "up to date" (SYSUP-03).
    readonly property bool partial: repoError !== "" || aurError !== "" || flatpakError !== ""
    // The list under each group stays short; the terminal shows all of it.
    readonly property int shown: 8

    // Arch Security (INT-DEV-07): installed packages with open advisories.
    // One download of the public tracker per check, only while enabled.
    readonly property string securityId: "INT-DEV-07"
    readonly property bool securityEnabled: CortetsuConfig.integrationEnabled(securityId)
    // idle | running | ready | error
    property string securityState: "idle"
    property string securityError: ""
    property var advisories: []

    function receiveSecurity(text: string): void {
        try {
            const data = JSON.parse(text);
            if (!Array.isArray(data?.advisories) || typeof data.error !== "string")
                throw new Error("invalid");
            root.advisories = data.advisories;
            root.securityError = data.error;
            root.securityState = data.error === "" ? "ready" : "error";
        } catch (failure) {
            root.advisories = [];
            root.securityError = qsTr("La respuesta del registro de seguridad no se pudo leer");
            root.securityState = "error";
        }
    }

    // Turning it on answers at once instead of waiting for the next check.
    onSecurityEnabledChanged: if (securityEnabled) {
        if (!security.running) {
            root.securityState = "running";
            security.running = true;
        }
    } else {
        root.securityState = "idle";
        security.running = false;
        root.advisories = [];
    }

    function check(): void {
        if (probe.running)
            return;
        root.checkState = "running";
        root.checkError = "";
        probe.running = true;
        if (root.securityEnabled && !security.running) {
            root.securityState = "running";
            security.running = true;
        }
    }

    function receive(text: string): void {
        try {
            const data = JSON.parse(text);
            // ARCHAUD-02: a malformed answer is an error, never "no updates".
            if (!Array.isArray(data?.repo) || !Array.isArray(data?.aur)
                    || (data.flatpak !== undefined && !Array.isArray(data.flatpak)))
                throw new Error("invalid");
            root.repo = data.repo;
            root.aur = data.aur;
            root.flatpak = data.flatpak ?? [];
            root.flatpakError = data.flatpakError ?? "";
            root.hasFlatpak = data.hasFlatpak === true;
            root.repoError = data.repoError ?? "";
            root.aurError = data.aurError ?? "";
            root.hasYay = data.hasYay !== false;
            root.checkedAt = new Date();
            root.checkState = "ready";
        } catch (failure) {
            root.checkError = qsTr("La respuesta de la comprobación no se pudo leer");
            root.checkState = "error";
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
        command: ["cortetsu-system-updates"]
        stdout: StdioCollector { id: probeOutput }
        onExited: code => {
            if (code === 0 && probeOutput.text.trim().length > 0)
                root.receive(probeOutput.text);
            else {
                root.checkError = qsTr("La comprobación terminó con el código %1").arg(code);
                root.checkState = "error";
            }
        }
    }

    // startup inventory: cortetsu:settings-arch-security (on request, opt-in)
    Process {
        id: security
        command: ["cortetsu-arch-security"]
        stdout: StdioCollector { id: securityOutput }
        onExited: code => {
            // A run stopped by disabling (or re-enabling mid-run) is not an error.
            if (!root.securityEnabled || root.securityState !== "running")
                return;
            if (code === 0 && securityOutput.text.trim().length > 0)
                root.receiveSecurity(securityOutput.text);
            else {
                root.securityError = qsTr("La consulta de seguridad terminó con el código %1").arg(code);
                root.securityState = "error";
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
            detail: qsTr("sudo pacman -Syu en una terminal, sin tocar AUR")
            actionLabel: qsTr("Actualizar")
            actionIcon: "inventory_2"
            actionDisabled: root.checkState === "running"
            onActivated: root.runInTerminal("sudo pacman -Syu", qsTr("Actualizar pacman"))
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

    Repeater {
        model: root.checkState === "ready" ? [
            { key: "repo", title: qsTr("Repositorios oficiales"), icon: "inventory_2", items: root.repo, error: root.repoError },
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

    SettingsGroup {
        objectName: "updates-security"
        title: root.securityState === "ready" && root.advisories.length > 0
            ? qsTr("Avisos de seguridad · %1").arg(root.advisories.length) : qsTr("Avisos de seguridad")
        icon: "security"

        SettingToggleRow {
            objectName: "archSecurityToggle"
            title: qsTr("Consultar Arch Security")
            detail: qsTr("Al buscar actualizaciones descarga el registro público security.archlinux.org y lo compara con los paquetes instalados; no envía la lista de paquetes")
            checked: root.securityEnabled
            onToggled: checked => CortetsuConfig.setIntegrationEnabled(root.securityId, checked)
        }

        SettingValueRow {
            visible: root.securityEnabled && root.securityState !== "ready"
            title: root.securityState === "running" ? qsTr("Consultando…")
                : root.securityState === "error" ? qsTr("No se pudo consultar") : qsTr("Sin consultar")
            detail: root.securityState === "error" ? root.securityError : qsTr("Se consulta junto con «Buscar actualizaciones»")
            attention: root.securityState === "error"
        }

        SettingValueRow {
            visible: root.securityState === "ready" && root.advisories.length === 0
            title: qsTr("Ningún paquete instalado tiene avisos abiertos")
        }

        Repeater {
            model: root.securityState === "ready" ? root.advisories.slice(0, root.shown) : []
            delegate: SettingValueRow {
                required property var modelData
                title: `${modelData.package} · ${modelData.group}`
                detail: modelData.fixed
                    ? qsTr("Instalada %1; corregida en %2 · %3").arg(modelData.installed).arg(modelData.fixed).arg(modelData.type)
                    : qsTr("Instalada %1; aún sin versión corregida · %2").arg(modelData.installed).arg(modelData.type)
                value: modelData.severity
                attention: modelData.severity === "Critical" || modelData.severity === "High"
            }
        }

        SettingValueRow {
            visible: root.securityState === "ready" && root.advisories.length > root.shown
            title: qsTr("y %1 más").arg(root.advisories.length - root.shown)
            detail: qsTr("Lista completa en security.archlinux.org")
        }
    }
}
