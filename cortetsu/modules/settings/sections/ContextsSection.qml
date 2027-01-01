pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import "../../../services"
import "../../../theme"
import "../.."
import "../controls"
import "../../../theme/ThemeProfiles.js" as ThemeProfiles

// Ajustes → Contextos. Pick a context to see what it changes; activate,
// deactivate, copy, edit, export and import. Built-in contexts are read
// only: copying one gives an editable version.
ColumnLayout {
    id: root

    required property var context

    readonly property string home: Quickshell.env("HOME") || ""
    property string selectedId: CortetsuContexts.activeId || "university"
    readonly property var selected: CortetsuContexts.contexts.find(c => c.id === root.selectedId) ?? CortetsuContexts.contexts[0]
    readonly property bool editable: root.selected && !root.selected.builtin
    readonly property bool selectedActive: root.selected && CortetsuContexts.activeId === root.selected.id
    property string transferPath: root.home + "/cortetsu-context.json"

    // Choices per setting. "keep" means the context leaves it alone.
    function options(key: string): var {
        const spec = CortetsuContexts.keys[key];
        const keep = [{ value: "keep", label: qsTr("Sin cambio") }];
        if (spec.kind === "bool")
            return keep.concat([{ value: true, label: qsTr("Activar") }, { value: false, label: qsTr("Desactivar") }]);
        if (key === "themeId")
            return keep.concat(ThemeProfiles.catalog.map(theme => ({ value: theme.id, label: theme.name })));
        if (key === "bottomHub.spacing")
            return keep.concat([{ value: "compact", label: qsTr("Compacta") }, { value: "standard", label: qsTr("Normal") }, { value: "airy", label: qsTr("Amplia") }]);
        if (key === "powerProfile")
            return keep.concat([{ value: "power-saver", label: qsTr("Ahorro") }, { value: "balanced", label: qsTr("Equilibrado") }, { value: "performance", label: qsTr("Rendimiento") }]);
        return keep.concat([1000, 1500, 3000, 5000, 10000].map(ms => ({ value: ms, label: qsTr("%1 s").arg(ms / 1000) })));
    }

    // How a setting's value reads in a built-in context.
    function valueLabel(key: string, value): string {
        if (value === undefined)
            return "";
        const option = root.options(key).find(item => item.value === value);
        if (typeof value === "boolean")
            return value ? qsTr("Activado") : qsTr("Desactivado");
        return option ? option.label : String(value);
    }

    readonly property var selectedWallpaperProfiles: CortetsuContexts.record.wallpaperProfiles[selected?.id] ?? ({})
    readonly property var wallpaperMonitors: Array.from(new Set(Object.keys(Orbital.preferences.profiles ?? {})
        .concat(Object.keys(selectedWallpaperProfiles)))).sort()

    spacing: CortetsuDesign.spacingSection

    SettingsGroup {
        title: qsTr("Contexto activo")
        icon: "tune"
        detail: qsTr("Un contexto cambia varios ajustes a la vez. Al desactivarlo vuelven los valores anteriores, salvo los que cambiaste mientras estaba activo.")

        SettingValueRow {
            objectName: "activeContext"
            title: CortetsuContexts.active ? CortetsuContexts.active.name : qsTr("Ninguno")
            detail: CortetsuContexts.error || CortetsuContexts.notice
                || (CortetsuContexts.active ? "" : qsTr("Elige uno abajo para ver qué cambia y actívalo"))
            attention: CortetsuContexts.error.length > 0
            value: !CortetsuContexts.active ? "" : CortetsuContexts.automaticActive ? qsTr("Automático · %1").arg(CortetsuContexts.situation()) : CortetsuContexts.situation()
        }

        SettingActionRow {
            objectName: "contextSaveAgain"
            visible: CortetsuContexts.unsaved
            title: qsTr("Falta guardar el estado de los contextos")
            detail: CortetsuContexts.changedOutside ? qsTr("contexts.json cambió fuera de Cortetsu. Guardar escribe encima lo que hay ahora; no vuelve a aplicar nada")
                : qsTr("Lo que ves está aplicado. Si cierras la sesión antes de guardarlo, Cortetsu no sabrá cómo volver. Guardar no vuelve a aplicar nada")
            detailMaxLines: 3
            status: "error"
            actionLabel: qsTr("Guardar otra vez")
            confirm: CortetsuContexts.changedOutside
            onActivated: CortetsuContexts.saveAgain()
        }

        Repeater {
            model: CortetsuContexts.failures
            delegate: SettingActionRow {
                required property string modelData
                objectName: `contextRetry-${modelData}`
                title: qsTr("%1 sigue pendiente").arg(CortetsuContexts.describe(modelData))
                detail: modelData !== "output" || CortetsuAudio.sinks.some(node => node.name === CortetsuContexts.active?.output) ? qsTr("Se pidió y no se vio el cambio. Lo demás ya está aplicado")
                    : qsTr("La salida no está conectada. Conéctala y vuelve a pedirla; mientras, se queda la que hay")
                status: "error"
                actionLabel: qsTr("Volver a pedir")
                actionIcon: "refresh"
                onActivated: CortetsuContexts.retry(modelData)
            }
        }

        SettingActionRow {
            objectName: "contextLeftover"
            visible: CortetsuContexts.leftover.length > 0
            title: qsTr("«%1» dejó ajustes puestos").arg(CortetsuContexts.leftoverName)
            detail: qsTr("La versión anterior de Cortetsu cerró el contexto sin conocerlos: %1. Siguen como estaban hasta que decidas").arg(CortetsuContexts.leftover.map(CortetsuContexts.describe).join(", "))
            detailMaxLines: 4
            actionLabel: qsTr("Devolver lo de antes")
            actionIcon: "undo"
            onActivated: CortetsuContexts.giveBackLeftover()
        }
        SettingActionRow {
            objectName: "contextLeftoverKeep"
            visible: CortetsuContexts.leftover.length > 0
            title: qsTr("Dejarlos así")
            detail: qsTr("Pasan a ser tus ajustes y no se vuelve a preguntar")
            actionLabel: qsTr("Dejar")
            onActivated: CortetsuContexts.keepLeftover()
        }

        SettingActionRow {
            objectName: "deactivateContext"
            visible: CortetsuContexts.activeId.length > 0
            title: qsTr("Desactivar el contexto")
            detail: qsTr("Restaura los ajustes que el contexto cambió")
            actionLabel: qsTr("Desactivar")
            onActivated: CortetsuContexts.deactivate()
        }

        SettingSelectRow {
            objectName: "contextChoice"
            Layout.fillWidth: true
            title: qsTr("Contextos")
            options: CortetsuContexts.contexts.map(c => ({ value: c.id, label: c.name, icon: c.icon }))
            current: root.selected?.id
            onChosen: value => root.selectedId = value
        }
    }

    SettingsGroup {
        title: qsTr("Cambio automático")
        icon: "auto_mode"
        collapsible: true
        SettingToggleRow {
            title: qsTr("Gaming con juegos de Steam")
            detail: qsTr("Activa Gaming al detectar una ventana de juego de Steam en pantalla completa")
            checked: CortetsuContexts.automation.gaming
            disabled: !CortetsuContexts.loaded
            onToggled: enabled => CortetsuContexts.configureAutomation({ gaming: enabled })
        }
        SettingTextRow {
            visible: CortetsuContexts.automation.gaming
            title: qsTr("IDs de juegos de Steam")
            detail: qsTr("Sepáralos con comas. Vacío incluye todos los juegos detectados.")
            value: CortetsuContexts.automation.steamIds.join(", ")
            onCommitted: value => CortetsuContexts.configureSteamIds(value)
        }
        SettingToggleRow {
            title: qsTr("Cambiar a Batería al desconectar")
            detail: qsTr("Gaming tiene prioridad mientras hay un juego en pantalla completa")
            checked: CortetsuContexts.automation.battery
            disabled: !CortetsuContexts.loaded
            onToggled: enabled => CortetsuContexts.configureAutomation({ battery: enabled })
        }
        SettingActionRow {
            visible: CortetsuContexts.manualOverride && (CortetsuContexts.automation.gaming || CortetsuContexts.automation.battery)
            title: qsTr("Cambio automático en pausa")
            detail: qsTr("Se conserva tu elección manual")
            actionLabel: qsTr("Reanudar")
            onActivated: CortetsuContexts.resumeAutomation()
        }
    }

    SettingsGroup {
        title: qsTr("Durante un juego")
        icon: "sports_esports"
        SettingToggleRow {
            objectName: "gameSummary"
            title: qsTr("Decir cómo fue la partida")
            detail: qsTr("FPS, 1 % peor y temperatura, comparados con la vez anterior. Solo en juegos abiertos con MangoHud: añade tres líneas a su configuración y las quita al apagarlo")
            detailMaxLines: 4
            checked: CortetsuConfig.gameSummary
            onToggled: enabled => {
                CortetsuConfig.gameSummary = enabled;
                CortetsuConfig.save();
            }
        }
        SettingToggleRow {
            objectName: "gameReplay"
            title: qsTr("Poder guardar los últimos 30 segundos")
            detail: qsTr("Con un juego de Steam a pantalla completa, SUPER+ALT+P escribe lo que acaba de pasar en la carpeta de grabaciones. Mientras tanto se graba en memoria todo el monitor, con sus avisos y su sonido, sin micrófono")
            detailMaxLines: 5
            checked: CortetsuConfig.gameReplay
            onToggled: enabled => {
                CortetsuConfig.gameReplay = enabled;
                CortetsuConfig.save();
            }
        }
        SettingToggleRow {
            objectName: "gameTearing"
            title: qsTr("Mostrar cada fotograma sin esperar (tearing)")
            detail: qsTr("Con el modo juego activado, puede reducir el retardo de los controles a cambio de cortes en la imagen y menos FPS. Se aplica la próxima vez que se active el modo juego")
            detailMaxLines: 4
            checked: CortetsuConfig.gameTearing
            onToggled: enabled => {
                CortetsuConfig.gameTearing = enabled;
                CortetsuConfig.save();
            }
        }
    }

    SettingsGroup {
        visible: !!root.selected
        title: qsTr("Fondos por monitor")
        icon: "wallpaper"
        collapsible: true
        detail: qsTr("El contexto puede aplicar un perfil de Orbital por monitor y restaurar el fondo anterior al salir.")

        SettingValueRow {
            visible: root.wallpaperMonitors.length === 0
            title: qsTr("No hay perfiles de Orbital")
            detail: qsTr("Guarda primero un perfil desde el inspector de Orbital Studio.")
        }

        Repeater {
            model: root.wallpaperMonitors
            delegate: SettingSelectRow {
                id: wallpaperRow
                required property string modelData
                Layout.fillWidth: true
                title: modelData
                detail: root.selectedActive && CortetsuContexts.orbitalOverrides.includes(modelData)
                    ? qsTr("Se conserva tu cambio manual en este monitor") : ""
                readonly property string assigned: root.selectedWallpaperProfiles[modelData] ?? ""
                readonly property var profileNames: Object.keys(Orbital.preferences.profiles?.[modelData] ?? {}).sort()
                options: [{ value: "", label: qsTr("Sin cambio") }].concat(
                    profileNames.map(name => ({ value: name, label: name })),
                    assigned && !profileNames.includes(assigned)
                        ? [{ value: assigned, label: qsTr("%1 (no disponible)").arg(assigned) }] : [])
                current: assigned
                onChosen: value => CortetsuContexts.bindOrbitalProfile(root.selected.id, wallpaperRow.modelData, value)
            }
        }
    }

    SettingsGroup {
        visible: !!root.selected
        title: root.selected?.name ?? ""
        icon: root.selected?.icon ?? "tune"
        detail: root.selected?.summary ?? ""

        SettingActionRow {
            objectName: "toggleContext"
            title: root.selectedActive ? qsTr("Desactivar «%1»").arg(root.selected.name) : qsTr("Activar «%1»").arg(root.selected?.name ?? "")
            detail: root.selectedActive ? qsTr("Vuelven los valores anteriores")
                : CortetsuContexts.activeId.length > 0 ? qsTr("Primero se desactiva el contexto activo")
                : qsTr("Los ajustes de abajo se aplican al momento")
            actionLabel: root.selectedActive ? qsTr("Desactivar") : qsTr("Activar")
            actionDisabled: !CortetsuContexts.loaded
            onActivated: CortetsuContexts.toggle(root.selected.id)
        }

        SettingTextRow {
            objectName: "contextName"
            visible: root.editable
            title: qsTr("Nombre")
            value: root.selected?.name ?? ""
            onCommitted: value => CortetsuContexts.update(root.selected.id, { name: value })
        }

        SettingSelectRow {
            objectName: "contextScene"
            Layout.fillWidth: true
            visible: root.editable && (DesktopScenes.scenes.length > 0 || !!root.selected?.scene)
            presentation: "dropdown"
            title: qsTr("Escena")
            detail: ({ missing: qsTr("Ya no está: el contexto no se activará hasta que elijas otra"),
                choose: qsTr("Falta decir qué monitor es cada uno: pruébala una vez en Escenas y el contexto podrá activarse"),
                blocked: DesktopScenes.blockedText })[root.selected?.scene ? DesktopScenes.prepare(root.selected.scene).reason : ""] ?? ""
            detailMaxLines: 3
            options: [{ value: "", label: qsTr("Sin cambio") }].concat(DesktopScenes.scenes.map(scene => ({ value: scene.id, label: scene.label })))
            current: root.selected?.scene ?? ""
            onChosen: value => CortetsuContexts.update(root.selected.id, { scene: value })
        }

        SettingSelectRow {
            objectName: "contextOutput"
            Layout.fillWidth: true
            visible: root.editable && (CortetsuAudio.sinks.length > 1 || !!root.selected?.output)
            presentation: "dropdown"
            title: qsTr("Salida de audio")
            detail: root.selected?.output && !CortetsuAudio.sinks.some(node => node.name === root.selected.output) ? qsTr("No está conectada: al activarlo se deja la que haya")
                : CortetsuAudio.streams.length > 0 ? qsTr("Ahora movería: %1").arg(Array.from(new Set(CortetsuAudio.streams.map(node => CortetsuAudio.getStreamName(node)))).join(", ")) : qsTr("Ahora no suena nada")
            options: [{ value: "", label: qsTr("Sin cambio") }].concat(CortetsuAudio.sinks.map(node => ({ value: node.name, label: CortetsuAudio.nodeLabel(node) })))
            current: root.selected?.output ?? ""
            onChosen: value => CortetsuContexts.update(root.selected.id, { output: value })
        }

        // A built-in context is read only: what it changes reads as plain
        // values. A context of one's own offers every setting to edit.
        Repeater {
            model: Object.keys(CortetsuContexts.keys)
            delegate: ColumnLayout {
                id: settingRow
                required property string modelData
                readonly property var setting: root.selected?.settings[modelData]
                // Said before activating too, with the rule the service applies.
                readonly property string skippedNote: root.selectedActive
                    ? (CortetsuContexts.skipped.includes(modelData) ? qsTr("Lo gestiona la automatización; el contexto no lo tocó") : "")
                    : (setting !== undefined && CortetsuContexts.ownedByAutomation(modelData) ? qsTr("Lo gestiona la automatización; el contexto no lo tocará") : "")
                Layout.fillWidth: true
                spacing: 0
                visible: root.editable || setting !== undefined

                SettingSelectRow {
                    Layout.fillWidth: true
                    visible: root.editable
                    title: CortetsuContexts.describe(settingRow.modelData)
                    detail: settingRow.skippedNote
                    options: root.options(settingRow.modelData)
                    current: settingRow.setting === undefined ? "keep" : settingRow.setting
                    onChosen: value => CortetsuContexts.setSetting(root.selected.id, settingRow.modelData, value === "keep" ? undefined : value)
                }

                SettingValueRow {
                    Layout.fillWidth: true
                    visible: !root.editable
                    title: CortetsuContexts.describe(settingRow.modelData)
                    detail: settingRow.skippedNote
                    value: root.valueLabel(settingRow.modelData, settingRow.setting)
                }
            }
        }

        SettingActionRow {
            objectName: "duplicateContext"
            title: qsTr("Duplicar")
            detail: qsTr("Crea un contexto propio con estos ajustes para editarlo")
            actionLabel: qsTr("Duplicar")
            actionDisabled: CortetsuContexts.custom.length >= 32
            onActivated: {
                const id = CortetsuContexts.duplicate(root.selected.id);
                if (id.length > 0)
                    root.selectedId = id;
            }
        }

        SettingActionRow {
            objectName: "removeContext"
            visible: root.editable
            title: qsTr("Eliminar")
            detail: root.selectedActive ? qsTr("Se desactiva antes y vuelven los valores anteriores") : ""
            actionLabel: qsTr("Eliminar")
            danger: true
            confirm: true
            onActivated: {
                CortetsuContexts.remove(root.selected.id);
                root.selectedId = "university";
            }
        }
    }

    SettingsGroup {
        title: qsTr("Exportar e importar")
        icon: "save"
        detail: qsTr("Un contexto exportado solo contiene los ajustes de esta lista; al importar se descarta cualquier otro campo.")

        SettingTextRow {
            objectName: "contextPath"
            title: qsTr("Archivo")
            value: root.transferPath
            displayValue: root.home.length > 0 && root.transferPath.startsWith(root.home + "/")
                ? "~" + root.transferPath.slice(root.home.length) : root.transferPath
            placeholderText: qsTr("Ruta absoluta a un archivo JSON")
            fieldWidth: Math.max(260, width * 0.66)
            onCommitted: value => root.transferPath = value.trim()
        }

        SettingActionRow {
            objectName: "exportContext"
            title: qsTr("Exportar «%1»").arg(root.selected?.name ?? "")
            detail: qsTr("Si el archivo existe, se reemplaza")
            actionLabel: qsTr("Exportar")
            confirm: true
            onActivated: CortetsuContexts.exportTo(root.selected.id, root.transferPath)
        }

        SettingActionRow {
            objectName: "importContext"
            title: qsTr("Importar un contexto")
            detail: qsTr("Se añade como contexto propio; no se activa")
            actionLabel: qsTr("Importar")
            actionDisabled: CortetsuContexts.custom.length >= 32
            onActivated: CortetsuContexts.importFrom(root.transferPath)
        }
    }
}
