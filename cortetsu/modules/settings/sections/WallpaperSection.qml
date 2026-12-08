pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../components"
import "../../../services"
import "../../../theme"
import "../.."
import "../../CortetsuTypography.js" as CortetsuTypography
import ".."
import "../controls"

// The desktop behind the windows: the wallpaper as it is now, the way to
// change it, and a link to the widgets that sit on it.
ColumnLayout {
    id: root

    required property var context

    readonly property string status: CortetsuWallpapers.applyStatus
    property string requestedMonitor: context.screen?.name ?? ""
    readonly property string monitor: Quickshell.screens.some(screen => screen.name === requestedMonitor)
        ? requestedMonitor : Quickshell.screens[0]?.name || ""
    readonly property var output: Orbital.output(monitor)
    readonly property string activeLocation: output.state === "active" ? output.selection?.location ?? "" : ""
    readonly property var activeEntry: Orbital.libraryCatalog?.entries.find(entry => entry.location === root.activeLocation)
    readonly property string previewPath: activeLocation ? activeEntry?.preview ?? "" : CortetsuWallpapers.actualCurrent

    spacing: CortetsuDesign.spacingSection

    SettingsGroup {
        title: qsTr("Fondo actual")
        icon: "wallpaper"

        Flow {
            Layout.fillWidth: true
            Layout.leftMargin: CortetsuDesign.spacingStandard
            Layout.rightMargin: CortetsuDesign.spacingStandard
            spacing: CortetsuDesign.spacingCompact
            Repeater {
                model: Quickshell.screens
                delegate: CortetsuButton {
                    required property var modelData
                    compact: true
                    icon: "monitor"
                    label: modelData.name
                    active: root.monitor === modelData.name
                    onClicked: root.requestedMonitor = modelData.name
                }
            }
        }

        // The picture itself, at the screen's proportions, beside what it is
        // and what can be done with it.
        GridLayout {
            Layout.fillWidth: true
            Layout.margins: CortetsuDesign.spacingStandard
            columns: width >= 560 ? 2 : 1
            columnSpacing: CortetsuDesign.spacingComfortable
            rowSpacing: CortetsuDesign.spacingStandard

            Item {
                Layout.preferredWidth: Math.min(320, parent.width)
                Layout.preferredHeight: Layout.preferredWidth * 9 / 16

                Rectangle {
                    anchors.fill: parent
                    radius: CortetsuDesign.radiusMedium
                    color: CortetsuDesign.colorSurfaceHigh
                }

                CortetsuRoundedImage {
                    id: preview
                    objectName: "wallpaperPreview"
                    anchors.fill: parent
                    radius: CortetsuDesign.radiusMedium
                    source: root.previewPath ? "file://" + root.previewPath.split("/").map(encodeURIComponent).join("/") : ""
                }

                // Loading, missing or unreadable: say which instead of a bare icon.
                Column {
                    objectName: "wallpaperPreviewFallback"
                    anchors.centerIn: parent
                    width: parent.width - CortetsuDesign.spacingSection * 2
                    visible: preview.status !== Image.Ready
                    spacing: CortetsuDesign.spacingUnit

                    CortetsuIcon {
                        anchors.horizontalCenter: parent.horizontalCenter
                        text: !root.previewPath ? "hide_image"
                            : preview.status === Image.Loading ? "wallpaper" : "broken_image"
                        iconSize: CortetsuTypography.iconLargePx
                        color: CortetsuDesign.colorOnSurfaceVariant
                    }
                    CortetsuText {
                        width: parent.width
                        horizontalAlignment: Text.AlignHCenter
                        wrapMode: Text.WordWrap
                        text: !root.previewPath ? (root.activeLocation
                            ? (Orbital.libraryCatalog ? qsTr("Portada no disponible") : qsTr("Abre la biblioteca para leer la portada"))
                            : qsTr("Sin fondo de Cortetsu"))
                            : preview.status === Image.Loading ? qsTr("Cargando vista previa…")
                            : qsTr("No se puede abrir la imagen")
                        textSize: CortetsuTypography.labelSmallPx
                        color: CortetsuDesign.colorOnSurfaceVariant
                    }
                }
            }

            ColumnLayout {
                Layout.fillWidth: true
                Layout.alignment: Qt.AlignTop
                spacing: CortetsuDesign.spacingCompact

                SettingValueRow {
                    objectName: "wallpaperFile"
                    Layout.leftMargin: -CortetsuDesign.spacingStandard
                    Layout.rightMargin: -CortetsuDesign.spacingStandard
                    title: root.activeLocation ? qsTr("Orbital activo")
                        : root.status === "applying"
                        ? qsTr("Aplicando")
                        : root.status === "failed" ? qsTr("No se pudo aplicar") : qsTr("Imagen")
                    detail: root.activeLocation ? (root.previewPath ? qsTr("Portada del proyecto") : qsTr("Vista previa disponible en la biblioteca si el proyecto tiene portada"))
                        : root.status === "failed"
                        ? (CortetsuWallpapers.applyError || CortetsuWallpapers.applyStatusPath.split("/").pop())
                        : CortetsuWallpapers.actualCurrent
                    status: !root.activeLocation && root.status === "failed" ? "error" : ""
                    statusText: CortetsuWallpapers.applyError || qsTr("El fondo anterior sigue puesto")
                    value: root.activeLocation ? root.activeEntry?.title || root.activeLocation.split("/").pop()
                        : root.status === "applying"
                        ? CortetsuWallpapers.applyStatusPath.split("/").pop()
                        : root.context.wallpaperName.length > 0 ? root.context.wallpaperName : qsTr("Sin fondo")
                    attention: !root.activeLocation && root.status === "failed"
                }

                Flow {
                    Layout.fillWidth: true
                    spacing: CortetsuDesign.spacingCompact

                    CortetsuButton {
                        objectName: "openWallpaperManager"
                        icon: "collections"
                        label: qsTr("Elegir otro fondo")
                        active: true
                        onClicked: { Orbital.requestSteam(root.monitor); root.context.openSurface("wallpaperManager"); }
                    }

                    CortetsuButton {
                        objectName: "randomWallpaper"
                        icon: "shuffle"
                        label: qsTr("Aleatorio")
                        disabled: root.status === "applying"
                        onClicked: CortetsuWallpapers.applyRandom()
                    }
                }
            }
        }

        SettingToggleRow {
            title: qsTr("Cortetsu pone el fondo")
            detail: qsTr("Si se apaga, el escritorio queda sin fondo de Cortetsu")
            checked: CortetsuConfig.wallpaperEnabled
            preference: "wallpaperEnabled"
            onToggled: value => { CortetsuConfig.wallpaperEnabled = value; CortetsuConfig.save(); }
        }

        // INT-PERS-01, opt-in: off means no Wallhaven button and no request.
        SettingToggleRow {
            objectName: "wallhavenToggle"
            title: qsTr("Buscar fondos en Wallhaven")
            detail: qsTr("Añade Wallhaven a Orbital › Descubrir: búsqueda pública solo SFW, sin cuenta; las descargas van a la carpeta wallhaven de tus fondos")
            checked: CortetsuConfig.integrationEnabled("INT-PERS-01")
            onToggled: checked => CortetsuConfig.setIntegrationEnabled("INT-PERS-01", checked)
        }

        // INT-PERS-03, opt-in: reuses the forecast the shell already shows.
        SettingToggleRow {
            objectName: "weatherWallpaperToggle"
            title: qsTr("Fondo según el clima")
            detail: qsTr("Cuando cambia el cielo pone un fondo de %1/clima/<despejado, nublado, niebla, lluvia, nieve o tormenta>; de noche prueba antes <cielo>-noche. Sin carpeta no cambia nada").arg(CortetsuConfig.wallpaperDirectory)
            checked: CortetsuConfig.integrationEnabled("INT-PERS-03")
            onToggled: checked => CortetsuConfig.setIntegrationEnabled("INT-PERS-03", checked)
        }
    }

    // The 2.x desktop clock is now a widget among others.
    // Orbital per monitor: what the supervisor reports, with Stop and
    // Restore. The supervisor starts on demand only, so this group asks for
    // it with a button instead of starting it whenever the page opens.
    SettingsGroup {
        objectName: "orbitalMonitors"
        title: qsTr("Fondos animados")
        icon: "animation"
        detail: Orbital.available ? qsTr("Estado de Orbital en cada pantalla")
            : qsTr("El supervisor de Orbital no está en marcha; se inicia al abrir la biblioteca de Steam")

        SettingActionRow {
            visible: !Orbital.available
            title: qsTr("Consultar el estado")
            detail: Orbital.error
            status: Orbital.error.length > 0 ? "error" : ""
            statusText: Orbital.error
            actionLabel: qsTr("Consultar")
            onActivated: Orbital.ensure()
        }

        Repeater {
            model: Orbital.available ? Quickshell.screens : []
            delegate: SettingActionRow {
                id: monitorRow
                required property var modelData
                readonly property string name: modelData.name
                readonly property var output: Orbital.output(name)
                readonly property string phase: output.state ?? "stopped"
                readonly property bool running: Orbital.runningStates.includes(phase)
                readonly property var previous: Orbital.preferences.previous?.[name]
                readonly property string wallpaper: (output.selection?.location ?? "").split("/").pop()
                title: name
                detail: phase === "active" ? qsTr("Activo · %1").arg(wallpaper)
                    : phase === "paused" ? qsTr("En pausa · fondo estático")
                    : phase === "error" ? qsTr("Error: %1").arg(output.error?.message ?? output.error?.code ?? "")
                    : ["preparing", "applying"].includes(phase) ? qsTr("Cambiando de fondo…")
                    : qsTr("Fondo estático")
                status: phase === "error" ? "error" : ""
                actionLabel: running ? qsTr("Detener") : qsTr("Restaurar anterior")
                actionDisabled: !running && !previous
                onActivated: Orbital.send({ op: running ? "stop" : "restore", monitor: name })
            }
        }
    }

    SettingsGroup {
        title: qsTr("Sobre el fondo")
        icon: "widgets"

        SettingNavRow {
            objectName: "desktopWidgetsLink"
            title: qsTr("Widgets del escritorio")
            detail: qsTr("Reloj, calendario, clima, sistema, notas y más, por monitor")
            icon: "widgets"
            value: DesktopWidgets.items.length === 0 ? qsTr("Ninguno")
                : DesktopWidgets.items.length === 1 ? qsTr("1 widget") : qsTr("%1 widgets").arg(DesktopWidgets.items.length)
            onActivated: SettingsController.select("widgets")
        }
    }
}
