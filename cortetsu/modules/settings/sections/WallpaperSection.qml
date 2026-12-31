pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../components"
import "../../../services"
import "../../../theme"
import "../.."
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../wallpaper/WallpaperRotation.js" as Rotation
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

        SettingSelectRow {
            objectName: "wallpaperMonitor"
            leadingIcon: "monitor"
            title: qsTr("Pantalla")
            options: Quickshell.screens.map(screen => ({ value: screen.name, label: screen.name }))
            current: root.monitor
            onChosen: value => root.requestedMonitor = value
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

        SettingValueRow {
            objectName: "wallpaperChosenBy"
            visible: !root.activeLocation && CortetsuConfig.wallpaperEnabled
            title: qsTr("Quién lo eligió")
            detail: CortetsuWallpapers.chosenBy === "person" && CortetsuConfig.enabledIntegrations.includes("INT-PERS-03") ? qsTr("El clima lo respeta durante una hora y hasta que cambie el cielo") : ""
            value: ({ rotation: qsTr("La rotación"), weather: qsTr("El clima") })[CortetsuWallpapers.chosenBy] ?? qsTr("Tú")
        }

        SettingToggleRow {
            title: qsTr("Cortetsu pone el fondo")
            detail: qsTr("Si se apaga, el escritorio queda sin fondo de Cortetsu")
            checked: CortetsuConfig.wallpaperEnabled
            preference: "wallpaperEnabled"
            onToggled: value => { CortetsuConfig.wallpaperEnabled = value; CortetsuConfig.save(); }
        }

        // The dim layer: 0 % has no layer at all. It also darkens an Orbital
        // wallpaper; the lock screen and the windows are not touched.
        SettingSliderRow {
            objectName: "wallpaperDim"
            title: qsTr("Atenuar el fondo")
            detail: qsTr("Oscurece el fondo del escritorio para que los widgets y el reloj se lean mejor; no afecta al bloqueo ni a las ventanas")
            from: 0
            to: 80
            step: 5
            value: CortetsuConfig.wallpaperDim
            defaultValue: 0
            valueText: value > 0 ? qsTr("%1 %").arg(Math.round(value)) : qsTr("Sin atenuar")
            onMoved: next => { CortetsuConfig.wallpaperDim = Math.round(next); }
        }

        // Automatic rotation of the static wallpaper from the wallpaper folder
        // (the same one as "Aleatorio"), without repeating until the round ends.
        SettingSelectRow {
            objectName: "wallpaperRotation"
            leadingIcon: "autorenew"
            presentation: "dropdown"
            title: qsTr("Cambiar el fondo solo")
            detail: qsTr("Pone un fondo de tu carpeta sin repetir hasta agotarla, con el mismo camino que un cambio manual: el esquema de color sigue «Esquema según el fondo» (Ajustes › Esquema). Espera si el escritorio está bloqueado, en pantalla completa o en modo juego, y no toca los fondos animados")
            options: Rotation.INTERVALS.map(item => ({ value: item.id, label: item.label }))
            current: CortetsuConfig.wallpaperRotation
            defaultValue: "off"
            onChosen: value => { CortetsuConfig.wallpaperRotation = Rotation.sanitiseInterval(value); }
        }

        SettingValueRow {
            objectName: "wallpaperRotationStatus"
            visible: CortetsuWallpapers.rotation.enabled
            title: qsTr("Estado de la rotación")
            detail: CortetsuWallpapers.rotation.reason.length > 0
                ? qsTr("En pausa: %1").arg(CortetsuWallpapers.rotation.reason)
                : qsTr("%1 de %2 fondos mostrados en esta ronda").arg(CortetsuWallpapers.rotation.progress.seen).arg(CortetsuWallpapers.rotation.progress.total)
            value: CortetsuWallpapers.rotation.reason.length > 0 ? qsTr("En pausa") : qsTr("Activa")
        }

        SettingSelectRow {
            objectName: "wallpaperList"
            visible: CortetsuWallpapers.rotation.enabled && (CortetsuWallpapers.listOptions.length > 1 || CortetsuConfig.wallpaperList.length > 0)
            presentation: "dropdown"
            title: qsTr("De dónde salen")
            detail: CortetsuWallpapers.listOptions.includes(CortetsuConfig.wallpaperList) ? qsTr("Una carpeta dentro de la tuya o una etiqueta. Una escena puede elegir la suya")
                : qsTr("«%1» ya no existe").arg(CortetsuWallpapers.listLabel(CortetsuConfig.wallpaperList))
            options: CortetsuWallpapers.listOptions.map(id => ({ value: id, label: CortetsuWallpapers.listLabel(id) }))
            current: CortetsuConfig.wallpaperList
            defaultValue: ""
            onChosen: value => { CortetsuConfig.wallpaperList = value; CortetsuConfig.save(); }
        }
        SettingTextRow {
            objectName: "wallpaperLabels"
            visible: CortetsuWallpapers.rotation.enabled
            title: qsTr("Etiquetas de este fondo")
            detail: CortetsuWallpapers.listsWritable ? qsTr("Separadas por comas. Con una etiqueta tienes una lista") : qsTr("No se pudo leer lists.json; no se modifica")
            placeholderText: qsTr("noche, trabajo")
            disabled: !CortetsuWallpapers.listsWritable
            value: CortetsuWallpapers.lists ? CortetsuWallpapers.labelsOf(CortetsuWallpapers.actualCurrent).join(", ") : ""
            onCommitted: text => CortetsuWallpapers.setLabels(CortetsuWallpapers.actualCurrent, text.split(","))
        }
        SettingToggleRow {
            objectName: "wallpaperExcluded"
            visible: CortetsuWallpapers.rotation.enabled
            title: qsTr("No volver a poner este fondo")
            detail: qsTr("La rotación lo salta en todas las listas; a mano se puede elegir")
            checked: CortetsuWallpapers.lists ? CortetsuWallpapers.isExcluded(CortetsuWallpapers.actualCurrent) : false
            disabled: !CortetsuWallpapers.listsWritable
            onToggled: checked => CortetsuWallpapers.setExcluded(CortetsuWallpapers.actualCurrent, checked)
        }

        // INT-PERS-02, opt-in: off means no Workshop tab and no request. What
        // Steam already downloaded stays in Instalados.
        SettingToggleRow {
            objectName: "workshopToggle"
            title: qsTr("Explorar Steam Workshop")
            detail: qsTr("Añade Descubrir y Workshop a la biblioteca: consulta las páginas públicas de Steam, sin cuenta. Lo ya descargado se ve siempre en Instalados")
            checked: CortetsuConfig.integrationEnabled("INT-PERS-02")
            onToggled: checked => CortetsuConfig.setIntegrationEnabled("INT-PERS-02", checked)
        }

        // INT-PERS-03, opt-in: reuses the forecast the shell already shows.
        SettingToggleRow {
            objectName: "weatherWallpaperToggle"
            title: qsTr("Fondo según el clima")
            detail: qsTr("Cuando cambia el cielo pone un fondo de %1/clima/<despejado, nublado, niebla, lluvia, nieve o tormenta>; de noche prueba antes <cielo>-noche. Sin carpeta no cambia nada").arg(CortetsuConfig.wallpaperDirectory)
            checked: CortetsuConfig.enabledIntegrations.includes("INT-PERS-03")
            status: checked && !CortetsuConfig.integrationEnabled("INT-INFO-01") ? "error" : ""
            statusText: qsTr("Necesita el pronóstico: actívalo en Clima")
            onToggled: checked => {
                if (checked)
                    CortetsuWallpapers.forgetChoice();
                CortetsuConfig.setIntegrationEnabled("INT-PERS-03", checked);
            }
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
                    : phase === "paused" ? qsTr("%1 · fondo estático").arg(Orbital.pauseText(name))
                    : phase === "error" ? qsTr("Error: %1").arg(output.error?.message ?? output.error?.code ?? "")
                    : ["preparing", "applying"].includes(phase) ? qsTr("Cambiando de fondo…")
                    : qsTr("Fondo estático")
                status: phase === "error" ? "error" : ""
                actionLabel: running ? qsTr("Detener") : qsTr("Restaurar anterior")
                actionDisabled: !running && !previous
                onActivated: running ? Orbital.stop(name) : Orbital.send({ op: "restore", monitor: name })
            }
        }
    }
}
