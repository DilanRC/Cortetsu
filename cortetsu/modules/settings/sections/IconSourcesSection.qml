pragma ComponentBehavior: Bound

import QtQuick
import "../../../services"
import "../controls"

// Where more icon themes come from: official Arch packages, installed by
// pacman after a confirmation and polkit's password, and the projects' own
// pages. Nothing is downloaded or unpacked by the shell.
SettingsGroup {
    id: root

    objectName: "iconSources"
    layoutMode: "expander"
    title: qsTr("Conseguir más iconos")
    icon: "add_circle"
    detail: IconThemes.installError.length > 0 ? IconThemes.installError
        : IconThemes.installing.length > 0 ? qsTr("Instalando %1…").arg(IconThemes.installing)
        : IconThemes.catalogError.length > 0 ? IconThemes.catalogError
        : qsTr("Paquetes de los repositorios oficiales, firmados. Instalar pide tu contraseña y el tema aparece arriba al terminar, sin cerrar sesión")

    Component.onCompleted: {
        IconThemes.installError = "";
        IconThemes.refreshSources();
    }

    Repeater {
        model: IconThemes.sources

        SettingActionRow {
            id: row
            required property var modelData

            objectName: "iconSource-" + modelData.package
            title: modelData.name
            detail: qsTr("%1 · Licencia %2").arg(modelData.package).arg(modelData.license)
            status: IconThemes.installing === modelData.package ? "busy" : ""
            actionLabel: modelData.installed ? qsTr("Instalado") : qsTr("Instalar")
            actionIcon: modelData.installed ? "check" : "download"
            accessibleName: modelData.installed ? qsTr("%1 ya está instalado").arg(modelData.name) : qsTr("Instalar %1").arg(modelData.name)
            actionDisabled: modelData.installed || !IconThemes.canInstall || IconThemes.installing.length > 0
            confirm: true
            onActivated: IconThemes.install(modelData.package)
        }
    }

    Repeater {
        model: IconThemes.sources

        SettingActionRow {
            required property var modelData

            objectName: "iconProject-" + modelData.package
            title: qsTr("Página de %1").arg(modelData.name)
            detail: modelData.url
            actionLabel: qsTr("Abrir")
            actionIcon: "open_in_new"
            accessibleName: qsTr("Abrir la página de %1").arg(modelData.name)
            onActivated: Qt.openUrlExternally(modelData.url)
        }
    }

    SettingActionRow {
        objectName: "iconSource-wiki"
        title: qsTr("Wiki de Arch: iconos")
        detail: qsTr("Más temas y cómo instalarlos. Evita paquetes sueltos de sitios sin verificar y scripts de instalación")
        actionLabel: qsTr("Abrir")
        actionIcon: "open_in_new"
        accessibleName: qsTr("Abrir la wiki de Arch sobre iconos")
        onActivated: Qt.openUrlExternally("https://wiki.archlinux.org/title/Icons")
    }
}
