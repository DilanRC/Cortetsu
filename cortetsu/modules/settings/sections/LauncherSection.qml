pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../components"
import "../../../services"
import "../../../theme"
import "../.."
import "../controls"
import "../../launcher/services/LauncherProviders.js" as Providers

SettingsFlow {
    id: root

    required property var context

    property string actionPrefixError: ""

    SettingsGroup {
        title: qsTr("Lanzador")
        icon: "apps"

        SettingToggleRow {
            objectName: "launcherEnabled"
            title: qsTr("Lanzador")
            detail: qsTr("Si se apaga, la tecla SUPER no lo abre")
            checked: CortetsuConfig.launcher.enabled
            preference: "launcher.enabled"
            onToggled: value => { CortetsuConfig.launcher.enabled = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "launcherShowOnHover"
            title: qsTr("Abrir al acercar el puntero")
            detail: qsTr("Llevar el puntero al borde inferior muestra el lanzador")
            checked: CortetsuConfig.launcher.showOnHover
            preference: "launcher.showOnHover"
            disabled: !CortetsuConfig.launcher.enabled
            onToggled: value => { CortetsuConfig.launcher.showOnHover = value; CortetsuConfig.save(); }
        }

        LauncherVariantPicker {}

        SettingActionRow {
            title: qsTr("Probar el lanzador")
            detail: qsTr("Cierra Ajustes y abre el buscador en esta pantalla")
            actionLabel: qsTr("Abrir lanzador")
            actionIcon: "search"
            disabled: !CortetsuConfig.launcher.enabled
            onActivated: root.context.openSurface("launcher")
        }

        SettingTextRow {
            objectName: "actionPrefix"
            title: qsTr("Prefijo de acciones")
            detail: qsTr("Escribe este carácter antes de un comando, por ejemplo > calendario")
            value: CortetsuConfig.actionPrefix
            placeholderText: ">"
            status: root.actionPrefixError ? "error" : ""
            statusText: root.actionPrefixError
            onCommitted: value => {
                const prefix = value.trim();
                if (prefix.length !== 1 || prefix === CortetsuConfig.specialPrefix[0]) {
                    root.actionPrefixError = qsTr("Usa un carácter y evita el prefijo de selección %1").arg(CortetsuConfig.specialPrefix[0]);
                    return;
                }
                root.actionPrefixError = "";
                CortetsuConfig.actionPrefix = prefix;
                CortetsuConfig.save();
            }
        }
    }

    SettingsGroup {
        id: providers
        objectName: "launcherProviders"
        layoutMode: "boxed"
        title: qsTr("Proveedores")
        icon: "tune"
        detail: qsTr("Qué busca el lanzador. El orden es el de la paleta de comandos y el de los comandos rápidos")

        readonly property var order: Providers.order(CortetsuConfig.launcherProviderOrder)
        readonly property var labels: {
            const p = CortetsuConfig.actionPrefix;
            return {
                wallpapers: [qsTr("Fondos"), qsTr("%1wallpaper y los favoritos en la paleta").arg(p)],
                actions: [qsTr("Acciones"), qsTr("Los comandos tras %1 y en la paleta").arg(p)],
                calc: [qsTr("Calculadora"), qsTr("%1calc expresión").arg(p)],
                files: [qsTr("Archivos y proyectos"), qsTr("%1files nombre y %1proy nombre").arg(p)],
                emoji: [qsTr("Emojis"), qsTr("%1emoji nombre").arg(p)],
                schemes: [qsTr("Esquemas de color"), qsTr("%1scheme y %1variant").arg(p)],
                pages: [qsTr("Páginas de Ajustes"), qsTr("En la paleta")],
                windows: [qsTr("Ventanas abiertas y tmux"), qsTr("En la paleta, y %1tmux nombre").arg(p)],
                apps: [qsTr("Aplicaciones en la paleta"), qsTr("Sin prefijo, el lanzador siempre busca aplicaciones")]
            };
        }

        // Keyed by id: a move keeps every row, and with it the focused button.
        Repeater {
            model: ScriptModel { values: [...providers.order] }

            RowLayout {
                id: providerRow
                required property string modelData
                required property int index
                Layout.fillWidth: true
                Layout.rightMargin: CortetsuDesign.spacingCompact
                spacing: CortetsuDesign.spacingUnit

                SettingToggleRow {
                    objectName: `launcherProvider-${providerRow.modelData}`
                    Layout.fillWidth: true
                    title: providers.labels[providerRow.modelData][0]
                    detail: providers.labels[providerRow.modelData][1]
                    checked: Providers.on(CortetsuConfig.launcherProvidersOff, providerRow.modelData)
                    onToggled: value => {
                        const rest = CortetsuConfig.launcherProvidersOff.filter(id => id !== providerRow.modelData);
                        CortetsuConfig.launcherProvidersOff = value ? rest : rest.concat([providerRow.modelData]);
                    }
                }

                CortetsuButton {
                    objectName: `launcherProviderUp-${providerRow.modelData}`
                    compact: true
                    icon: "keyboard_arrow_up"
                    label: ""
                    tooltipText: qsTr("Subir")
                    Accessible.name: qsTr("Subir %1").arg(providers.labels[providerRow.modelData][0])
                    enabled: providerRow.index > 0
                    onClicked: CortetsuConfig.launcherProviderOrder = Providers.moved(providers.order, providerRow.modelData, -1)
                }
                CortetsuButton {
                    objectName: `launcherProviderDown-${providerRow.modelData}`
                    compact: true
                    icon: "keyboard_arrow_down"
                    label: ""
                    tooltipText: qsTr("Bajar")
                    Accessible.name: qsTr("Bajar %1").arg(providers.labels[providerRow.modelData][0])
                    enabled: providerRow.index < providers.order.length - 1
                    onClicked: CortetsuConfig.launcherProviderOrder = Providers.moved(providers.order, providerRow.modelData, 1)
                }
            }
        }
    }

    SettingsGroup {
        id: projectSpace
        title: qsTr("Al abrir un proyecto")
        icon: "code"
        detail: qsTr("Con %1proy. Lo que marques se abre con el editor en un escritorio libre; la próxima vez vuelves a esas ventanas").arg(CortetsuConfig.actionPrefix)

        function mark(part: string, on: bool): void {
            const rest = CortetsuConfig.projectSpace.filter(other => other !== part);
            CortetsuConfig.projectSpace = on ? rest.concat([part]) : rest;
            CortetsuConfig.save();
        }

        SettingToggleRow {
            objectName: "projectTerminal"
            title: qsTr("Terminal en su carpeta")
            checked: CortetsuConfig.projectSpace.includes("terminal")
            onToggled: value => projectSpace.mark("terminal", value)
        }

        SettingToggleRow {
            objectName: "projectBrowser"
            title: qsTr("Navegador en la página del repositorio")
            detail: qsTr("La del remoto «origin»; sin él, una ventana vacía")
            checked: CortetsuConfig.projectSpace.includes("browser")
            onToggled: value => projectSpace.mark("browser", value)
        }
    }

    SettingsGroup {
        title: qsTr("Búsqueda aproximada")
        icon: "manage_search"
        detail: qsTr("Aceptar nombres parecidos a lo escrito")

        SettingToggleRow {
            objectName: "fuzzyApplications"
            title: qsTr("Aplicaciones")
            checked: CortetsuConfig.useFuzzyApps
            preference: "useFuzzyApps"
            onToggled: value => { CortetsuConfig.useFuzzyApps = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "fuzzyActions"
            title: qsTr("Acciones")
            checked: CortetsuConfig.useFuzzyActions
            preference: "useFuzzyActions"
            onToggled: value => { CortetsuConfig.useFuzzyActions = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "fuzzySchemes"
            title: qsTr("Esquemas de color")
            checked: CortetsuConfig.useFuzzySchemes
            preference: "useFuzzySchemes"
            onToggled: value => { CortetsuConfig.useFuzzySchemes = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "fuzzyVariants"
            title: qsTr("Variantes de color")
            checked: CortetsuConfig.useFuzzyVariants
            preference: "useFuzzyVariants"
            onToggled: value => { CortetsuConfig.useFuzzyVariants = value; CortetsuConfig.save(); }
        }

        SettingToggleRow {
            objectName: "fuzzyWallpapers"
            title: qsTr("Fondos")
            checked: CortetsuConfig.useFuzzyWallpapers
            preference: "useFuzzyWallpapers"
            onToggled: value => { CortetsuConfig.useFuzzyWallpapers = value; CortetsuConfig.save(); }
        }
    }
}
