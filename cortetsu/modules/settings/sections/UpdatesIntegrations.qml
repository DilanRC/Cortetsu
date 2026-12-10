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


    function refresh(): void {
        startNews();
    }

    // Arch news (INT-DEV-04): the latest announcements, marking those
    // published after the last full upgrade. One download per check, only
    // while enabled. Security advisories are UpdatesAdvisories' job.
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

    spacing: CortetsuDesign.spacingSection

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
                // Deliberate second check at the launcher boundary.
                actionDisabled: !modelData.link.startsWith("https://archlinux.org/")
                actionIcon: "open_in_new"
                onActivated: CortetsuProcessLauncher.openUri(modelData.link)
            }
        }
    }
}
