pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell.Io
import "../../../services"
import "../../../theme"
import "../.."
import "../controls"
import "IntegrationProbe.js" as IntegrationProbe

// Opt-in integrations of Ajustes → Actualizar el sistema (docs/roadmap/
// 4.0-borrador/integraciones.md). UpdatesSection calls refresh() on each
// check; a disabled integration starts no process and makes no request.
ColumnLayout {
    id: root

    // Rows listed per group before "y N más".
    property int shown: 8

    function refresh(): void {
        startSecurity();
        startNews();
    }

    // Arch Security (INT-DEV-07): installed packages with open advisories.
    // One download of the public tracker per check, only while enabled.
    readonly property string securityId: "INT-DEV-07"
    readonly property bool securityEnabled: CortetsuConfig.integrationEnabled(securityId)
    // idle | running | ready | error
    property string securityState: "idle"
    property string securityError: ""
    property var advisories: []

    // Arch news (INT-DEV-04): the latest announcements, marking those
    // published after the last full upgrade. Same opt-in rules as above.
    readonly property string newsId: "INT-DEV-04"
    readonly property bool newsEnabled: CortetsuConfig.integrationEnabled(newsId)
    property string newsState: "idle"
    property string newsError: ""
    property var news: []
    property string lastUpgrade: ""
    readonly property int unreadNews: news.filter(item => item.unread).length

    function startNews(): void {
        if (root.newsEnabled && !newsProbe.running) {
            root.newsState = "running";
            newsProbe.running = true;
        }
    }

    function receiveNews(text: string): void {
        const data = IntegrationProbe.parse(text, "news");
        root.news = data?.news ?? [];
        root.lastUpgrade = typeof data?.lastUpgrade === "string" ? data.lastUpgrade : "";
        root.newsError = data ? data.error : qsTr("La respuesta de las noticias no se pudo leer");
        root.newsState = root.newsError === "" ? "ready" : "error";
    }

    onNewsEnabledChanged: if (newsEnabled) {
        startNews();
    } else {
        root.newsState = "idle";
        newsProbe.running = false;
        root.news = [];
        root.lastUpgrade = "";
        root.newsError = "";
    }

    function startSecurity(): void {
        if (root.securityEnabled && !security.running) {
            root.securityState = "running";
            security.running = true;
        }
    }

    function receiveSecurity(text: string): void {
        const data = IntegrationProbe.parse(text, "advisories");
        root.advisories = data?.advisories ?? [];
        root.securityError = data ? data.error : qsTr("La respuesta del registro de seguridad no se pudo leer");
        root.securityState = root.securityError === "" ? "ready" : "error";
    }

    // Turning it on answers at once instead of waiting for the next check.
    onSecurityEnabledChanged: if (securityEnabled) {
        startSecurity();
    } else {
        root.securityState = "idle";
        security.running = false;
        root.advisories = [];
    }


    // startup inventory: cortetsu:settings-arch-news (on request, opt-in)
    Process {
        id: newsProbe
        command: ["cortetsu-arch-news"]
        stdout: StdioCollector { id: newsOutput }
        onExited: code => {
            if (!root.newsEnabled)
                return;
            // Re-enabled while the stopped run was exiting: start a fresh one.
            if (root.newsState !== "running") {
                root.startNews();
                return;
            }
            if (code === 0 && newsOutput.text.trim().length > 0)
                root.receiveNews(newsOutput.text);
            else {
                root.newsError = qsTr("La consulta de noticias terminó con el código %1").arg(code);
                root.newsState = "error";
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
            if (!root.securityEnabled)
                return;
            if (root.securityState !== "running") {
                root.startSecurity();
                return;
            }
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

    SettingsGroup {
        objectName: "updates-news"
        title: root.newsState === "ready" && root.unreadNews > 0
            ? qsTr("Noticias de Arch · %1 sin leer").arg(root.unreadNews) : qsTr("Noticias de Arch")
        icon: "newspaper"

        SettingToggleRow {
            objectName: "archNewsToggle"
            title: qsTr("Consultar noticias de Arch")
            detail: qsTr("Al buscar actualizaciones descarga archlinux.org/feeds/news y marca lo publicado tras tu última actualización completa; ahí se anuncian las intervenciones manuales")
            checked: root.newsEnabled
            onToggled: checked => CortetsuConfig.setIntegrationEnabled(root.newsId, checked)
        }

        SettingValueRow {
            visible: root.newsEnabled && root.newsState !== "ready"
            title: root.newsState === "running" ? qsTr("Consultando…")
                : root.newsState === "error" ? qsTr("No se pudo consultar") : qsTr("Sin consultar")
            detail: root.newsState === "error" ? root.newsError : qsTr("Se consulta junto con «Buscar actualizaciones»")
            attention: root.newsState === "error"
        }

        SettingValueRow {
            visible: root.newsState === "ready" && root.lastUpgrade === ""
            title: qsTr("No se pudo determinar tu última actualización")
            detail: qsTr("pacman.log no registra ninguna actualización completa legible; revisa las noticias recientes antes de actualizar")
            attention: true
        }

        Repeater {
            model: root.newsState === "ready" ? root.news : []
            delegate: SettingActionRow {
                required property var modelData
                title: modelData.title
                detail: modelData.unread
                    ? qsTr("Publicada %1, después de tu última actualización: léela antes de actualizar").arg(CortetsuRegional.formatDate(new Date(modelData.date), "longDay", false))
                    : qsTr("Publicada %1").arg(CortetsuRegional.formatDate(new Date(modelData.date), "longDay", false))
                status: modelData.unread ? "error" : ""
                statusText: modelData.unread ? qsTr("Sin leer") : ""
                actionLabel: qsTr("Abrir")
                // Deliberate second check at the Qt.openUrlExternally boundary.
                actionDisabled: !modelData.link.startsWith("https://archlinux.org/")
                actionIcon: "open_in_new"
                onActivated: Qt.openUrlExternally(modelData.link)
            }
        }
    }
}
