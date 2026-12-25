pragma ComponentBehavior: Bound

import QtQuick
import "../../HubAnchor.js" as HubAnchor
import QtQuick.Layouts
import "../../../components"
import "../../../services"
import "../../../theme"
import "../.."
import "../controls"

SettingsColumns {
    id: root

    required property var context

    // "" edits the anchor every monitor shares; an output name, its own.
    property string anchorMonitor: ""
    readonly property var monitorNames: (CortetsuScreens.screens ?? []).map(screen => screen.name)
    readonly property bool hasOwnAnchor: anchorMonitor.length > 0
        && CortetsuConfig.bottomHub.hasOwnPlace(anchorMonitor)

    SettingsGroup {
        objectName: "hubPosition"
        title: qsTr("Posición")
        icon: "picture_in_picture"
        detail: qsTr("En qué borde de la pantalla se apoya el Hub. A los lados, sus islas se apilan.")

        SettingSelectRow {
            objectName: "hubAnchorMonitor"
            presentation: "dropdown"
            visible: root.monitorNames.length > 1
            title: qsTr("Pantalla")
            options: [{ value: "", label: qsTr("Todas"), icon: "desktop_windows", name: "hubMonitor-all" }]
                .concat(root.monitorNames.map(name => ({ value: name, label: name, icon: "monitor", name: `hubMonitor-${name}` })))
            current: root.anchorMonitor
            detail: root.anchorMonitor.length === 0
                ? qsTr("Vale para cada pantalla que no tenga una posición propia")
                : root.hasOwnAnchor ? qsTr("Esta pantalla tiene su propia posición")
                : qsTr("Esta pantalla sigue la posición común; elige una para darle la suya")
            onChosen: value => root.anchorMonitor = value
        }

        HubAnchorPicker {
            objectName: "hubAnchorPicker"
            current: root.anchorMonitor.length > 0
                ? CortetsuConfig.bottomHub.anchorFor(root.anchorMonitor)
                : CortetsuConfig.bottomHub.anchor
            onChosen: id => CortetsuConfig.bottomHub.setAnchor(root.anchorMonitor, id)
        }

        SettingActionRow {
            objectName: "hubEditMode"
            title: qsTr("Mover el Hub")
            detail: root.anchorMonitor.length > 0
                ? qsTr("Arrástralo a cualquier punto de un borde de %1 y guarda la posición").arg(root.anchorMonitor)
                : qsTr("Arrástralo a cualquier punto de un borde de la pantalla activa y guarda la posición")
            actionLabel: qsTr("Mover")
            actionIcon: "open_with"
            onActivated: HubEditState.begin(root.anchorMonitor.length > 0 ? root.anchorMonitor : (CortetsuShellState.forActive()?.modelData?.name ?? ""))
        }

        // A corner Hub can slide along its edge, away from its corner; the
        // spread anchors fill the edge and have nothing to slide.
        SettingSliderRow {
            readonly property string monitor: root.anchorMonitor.length > 0
                ? root.anchorMonitor : (CortetsuShellState.forActive()?.modelData?.name ?? "")
            objectName: "hubOffset"
            visible: CortetsuConfig.bottomHub.positionFor(monitor) < 0
                && HubAnchor.describe(CortetsuConfig.bottomHub.anchorFor(monitor)).pack !== "spread"
            title: qsTr("Distancia a la esquina · %1").arg(monitor)
            valueText: qsTr("%1 px").arg(CortetsuConfig.bottomHub.offsetFor(monitor))
            from: 0
            to: 1200
            step: 8
            value: CortetsuConfig.bottomHub.offsetFor(monitor)
            defaultValue: 0
            onMoved: value => CortetsuConfig.bottomHub.setOffset(monitor, value)
        }

        SettingActionRow {
            objectName: "hubAnchorCommon"
            visible: root.hasOwnAnchor
            title: qsTr("Usar la posición común")
            detail: qsTr("%1 vuelve a seguir la posición de todas las pantallas").arg(root.anchorMonitor)
            actionLabel: qsTr("Restablecer")
            actionIcon: "undo"
            onActivated: CortetsuConfig.bottomHub.clearAnchor(root.anchorMonitor)
        }
    }

    SettingsGroup {
        title: qsTr("Disposición")
        icon: "space_dashboard"
        detail: qsTr("Densidad, separación y orden de las islas a lo largo del borde")

        BarVariantPicker {}
        HubShapePicker {}

        SettingSelectRow {
            objectName: "hubSpacing"
            Layout.fillWidth: true
            title: qsTr("Separación entre islas")
            options: [
                { value: "compact", label: qsTr("Compacta") },
                { value: "standard", label: qsTr("Normal") },
                { value: "airy", label: qsTr("Amplia") }
            ]
            current: CortetsuConfig.bottomHub.spacing
            preference: "bottomHub.spacing"
            onChosen: value => CortetsuConfig.bottomHub.spacing = value
        }

        // Six orders of the three groups. The value is the order joined, so
        // a chip compares by string while the preference keeps the list.
        SettingSelectRow {
            objectName: "hubOrder"
            Layout.fillWidth: true
            title: qsTr("Orden de las islas")
            detail: qsTr("Desde el inicio del borde: izquierda en horizontal, arriba en lateral")
            readonly property var names: ({ core: qsTr("Núcleo"), apps: qsTr("Apps"), system: qsTr("Sistema") })
            options: [["core", "apps", "system"], ["core", "system", "apps"], ["apps", "core", "system"],
                      ["apps", "system", "core"], ["system", "core", "apps"], ["system", "apps", "core"]]
                .map(order => ({ value: order.join(","), label: order.map(group => names[group]).join(" · ") }))
            current: CortetsuConfig.bottomHub.order.join(",")
            defaultValue: CortetsuConfig.defaultOf("bottomHub.order").join(",")
            onChosen: value => CortetsuConfig.bottomHub.setOrder(value.split(","))
        }
    }

    SettingsGroup {
        title: qsTr("Segmentos")
        icon: "view_column"
        detail: qsTr("Qué grupos ocupan la barra")

        SettingToggleRow {
            objectName: "segmentMode"
            title: qsTr("Modo y espacios")
            detail: qsTr("Lanzador, fondo y espacios de trabajo")
            checked: CortetsuConfig.bottomHub.segments.mode
            preference: "bottomHub.segments.mode"
            onToggled: value => { CortetsuConfig.bottomHub.segments.mode = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "segmentMedia"
            title: qsTr("Lo que suena")
            detail: qsTr("Carátula, título y sonido mientras hay música o vídeo. Clic: pausa; rueda: cambia de pista; clic derecho: reproductor")
            checked: CortetsuConfig.bottomHub.segments.media
            preference: "bottomHub.segments.media"
            onToggled: value => { CortetsuConfig.bottomHub.segments.media = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "appsSegment"
            title: qsTr("Aplicaciones")
            detail: qsTr("Abiertas y fijadas")
            checked: CortetsuConfig.bottomHub.segments.apps
            preference: "bottomHub.segments.apps"
            onToggled: value => { CortetsuConfig.bottomHub.segments.apps = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            title: qsTr("Bandeja")
            detail: qsTr("Iconos de las aplicaciones en segundo plano")
            checked: CortetsuConfig.bottomHub.segments.tray
            preference: "bottomHub.segments.tray"
            onToggled: value => { CortetsuConfig.bottomHub.segments.tray = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "trayMonochromeIcons"
            title: qsTr("Iconos monocromos de la bandeja")
            detail: qsTr("Adaptar el color de los iconos al tema activo")
            checked: CortetsuConfig.bar.tray.recolour
            preference: "bar.tray.recolour"
            onToggled: value => { CortetsuConfig.bar.tray.recolour = value; }
        }
    }

    SettingsGroup {
        title: qsTr("Interacción")
        icon: "touch_app"

        SettingToggleRow {
            objectName: "barAutoHide"
            title: qsTr("Ocultar automáticamente")
            detail: qsTr("Ocultar el Hub al alejar el puntero; se revela desde su borde y también se abre con el atajo")
            checked: CortetsuConfig.bar.showOnHover
            preference: "bar.showOnHover"
            onToggled: value => { CortetsuConfig.bar.showOnHover = value; }
        }

        SettingToggleRow {
            title: qsTr("Detalle al pulsar un estado")
            detail: qsTr("Audio, red, Bluetooth y batería abren su panel desde la barra")
            checked: CortetsuConfig.bar.popouts.statusIcons
            preference: "bar.popouts.statusIcons"
            onToggled: value => { CortetsuConfig.bar.popouts.statusIcons = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            title: qsTr("Volumen con la rueda")
            detail: qsTr("Girar la rueda sobre la barra sube o baja el volumen")
            checked: CortetsuConfig.bar.scrollActions.volume
            preference: "bar.scrollActions.volume"
            onToggled: value => { CortetsuConfig.bar.scrollActions.volume = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "windowPreviews"
            title: qsTr("Ventanas al pasar el puntero")
            detail: qsTr("Detenerse sobre una aplicación abierta muestra sus ventanas; la tecla Menú las muestra siempre")
            checked: CortetsuConfig.bottomHub.windowPreviews
            preference: "bottomHub.windowPreviews"
            onToggled: value => { CortetsuConfig.bottomHub.windowPreviews = value; }
        }

        SettingToggleRow {
            objectName: "windowThumbnails"
            title: qsTr("Miniaturas de ventanas")
            detail: qsTr("Una imagen de cada ventana; desactivadas se ve el icono de la aplicación")
            checked: CortetsuConfig.bottomHub.windowThumbnails
            preference: "bottomHub.windowThumbnails"
            onToggled: value => { CortetsuConfig.bottomHub.windowThumbnails = value; }
        }
    }

    aside: [
        SettingsGroup {
            title: qsTr("Indicadores de estado")
            icon: "toggle_on"
            detail: qsTr("Qué muestra el grupo de la derecha")

            SettingToggleRow {
                objectName: "notificationCount"
                title: qsTr("Mostrar cantidad de notificaciones")
                detail: qsTr("Mostrar el total conservado en el historial junto al botón")
                checked: CortetsuConfig.bottomHub.statusCluster.showNotificationCount
                preference: "bottomHub.statusCluster.showNotificationCount"
                onToggled: value => { CortetsuConfig.bottomHub.statusCluster.showNotificationCount = value; CortetsuConfig.save(); }
            }

            SettingToggleRow {
                objectName: "statusValues"
                title: qsTr("Mostrar señal y batería")
                detail: qsTr("El porcentaje junto a los iconos de red y batería, con el Hub arriba o abajo")
                checked: CortetsuConfig.bottomHub.statusCluster.showValues
                preference: "bottomHub.statusCluster.showValues"
                onToggled: value => { CortetsuConfig.bottomHub.statusCluster.showValues = value; CortetsuConfig.save(); }
            }

            SettingToggleRow {
                title: qsTr("Audio")
                checked: CortetsuConfig.bottomHub.statusCluster.audio
                preference: "bottomHub.statusCluster.audio"
                onToggled: value => { CortetsuConfig.bottomHub.statusCluster.audio = value; CortetsuConfig.save(); }
            }

            SettingToggleRow {
                title: qsTr("Red")
                checked: CortetsuConfig.bottomHub.statusCluster.network
                preference: "bottomHub.statusCluster.network"
                onToggled: value => { CortetsuConfig.bottomHub.statusCluster.network = value; CortetsuConfig.save(); }
            }

            SettingToggleRow {
                title: qsTr("Bluetooth")
                checked: CortetsuConfig.bottomHub.statusCluster.bluetooth
                preference: "bottomHub.statusCluster.bluetooth"
                onToggled: value => { CortetsuConfig.bottomHub.statusCluster.bluetooth = value; CortetsuConfig.save(); }
            }

            SettingToggleRow {
                title: qsTr("Batería")
                checked: CortetsuConfig.bottomHub.statusCluster.battery
                preference: "bottomHub.statusCluster.battery"
                onToggled: value => { CortetsuConfig.bottomHub.statusCluster.battery = value; CortetsuConfig.save(); }
            }
        },

        SettingsGroup {
            title: qsTr("Espacios de trabajo")
            icon: "workspaces"
            detail: qsTr("Cuántos espacios muestra el Hub alrededor del activo")

            SettingSliderRow {
                objectName: "workspacesShown"
                title: qsTr("Espacios visibles")
                valueText: qsTr("%1").arg(CortetsuConfig.workspacesShown)
                from: 1
                to: 20
                step: 1
                value: CortetsuConfig.workspacesShown
                preference: "workspacesShown"
                onMoved: value => CortetsuConfig.setWorkspacesShown(Math.round(value))
            }

            SettingToggleRow {
                objectName: "workspaceNumbers"
                title: qsTr("Mostrar números")
                detail: qsTr("Usar cifras en lugar de indicadores gráficos")
                checked: CortetsuConfig.bar.workspaces.displayType === 1
                defaultValue: CortetsuConfig.defaultOf("bar.workspaces.displayType") === 1
                onToggled: value => {
                    CortetsuConfig.bar.workspaces.displayType = value ? 1 : 0;
                    CortetsuConfig.save();
                }
            }

            SettingToggleRow {
                objectName: "workspaceAppIcons"
                title: qsTr("Icono de la aplicación")
                detail: qsTr("Mostrar el icono de una ventana en los espacios ocupados")
                checked: CortetsuConfig.bar.workspaces.showAppIcons
                preference: "bar.workspaces.showAppIcons"
                onToggled: value => { CortetsuConfig.bar.workspaces.showAppIcons = value; }
            }

            SettingToggleRow {
                objectName: "workspaceMonochromeIcons"
                title: qsTr("Iconos monocromos")
                detail: qsTr("Aplicar el color de texto del tema a los iconos de aplicación")
                checked: CortetsuConfig.bar.workspaces.monochromeIcons
                preference: "bar.workspaces.monochromeIcons"
                onToggled: value => { CortetsuConfig.bar.workspaces.monochromeIcons = value; }
            }

            SettingToggleRow {
                objectName: "perMonitorWorkspaces"
                title: qsTr("Espacios por monitor")
                detail: qsTr("Cada pantalla marca el espacio activo de su propio monitor")
                checked: CortetsuConfig.bar.workspaces.perMonitorWorkspaces
                preference: "bar.workspaces.perMonitorWorkspaces"
                onToggled: value => { CortetsuConfig.bar.workspaces.perMonitorWorkspaces = value; CortetsuConfig.save(); }
            }
        }
    ]
}
