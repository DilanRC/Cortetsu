pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import "../../../components"
import "../../../services"
import "../../../theme"
import "../../../utils"
import "../.."
import ".."
import "../controls"
import "../../CortetsuTypography.js" as CortetsuTypography
import "../../CortetsuOverlayPolicy.js" as OverlayPolicy

// Ajustes → Personalización → Escenas. Saves the desktop under a name, tries a
// scene on the real desktop before keeping it, and exchanges them as files.
ColumnLayout {
    id: root

    required property var context
    property string openId: ""
    property string againstId: ""
    property string message: ""
    readonly property var openScene: DesktopScenes.find(openId)
    Component.onDestruction: DesktopScenes.dropImport()

    spacing: CortetsuDesign.spacingSection

    function tryScene(id: string): void {
        if (!DesktopScenes.preview(id))
            return;
        const name = Object.values(DesktopScenes.plan.assign)[0];
        const screen = Quickshell.screens.find(s => s.name === name) ?? Quickshell.screens[0];
        root.context.screenState.settings = false;
        Qt.callLater(() => OverlayPolicy.open(CortetsuShellState.allStates(), CortetsuShellState.forScreen(screen), "desktopWidgets"));
    }
    function slug(label: string): string {
        return label.normalize("NFD").replace(/[\u0300-\u036f]/g, "").toLowerCase().replace(/[^a-z0-9]+/g, "-").replace(/^-|-$/g, "") || "escena";
    }
    function differences(a: var, b: var): var {
        const title = type => DesktopWidgets.info(type)?.title ?? type;
        const lines = DesktopScenes.compare(a.id, b.id).map(change => {
            const where = DesktopScenes.roleLabel(change.role);
            return ({
                "only-first": qsTr("Solo «%1» tiene %2").arg(a.label).arg(where), "only-second": qsTr("Solo «%1» tiene %2").arg(b.label).arg(where),
                removed: qsTr("%1 solo está en «%2» (%3)").arg(title(change.type)).arg(a.label).arg(where),
                added: qsTr("%1 solo está en «%2» (%3)").arg(title(change.type)).arg(b.label).arg(where),
                changed: qsTr("%1 cambia de sitio, tamaño u opciones (%2)").arg(title(change.type)).arg(where),
                hub: qsTr("Las islas del Hub son distintas (%1)").arg(where)
            })[change.kind];
        });
        return lines.length > 0 ? lines : [qsTr("Son iguales")];
    }

    SettingsGroup {
        title: qsTr("Escenas")
        icon: "space_dashboard"
        detail: qsTr("Dónde va cada widget y cada isla del Hub en cada pantalla. No guardan el texto de tus notas ni cambian la resolución")

        StoredFileRows {
            owner: DesktopScenes
            disk: DesktopScenes.file
            readable: DesktopScenes.scenes.length === 1 ? qsTr("1 escena") : qsTr("%1 escenas").arg(DesktopScenes.scenes.length)
        }
        SettingTextRow {
            objectName: "sceneSaveAs"
            title: qsTr("Guardar el escritorio como escena")
            detail: DesktopScenes.full ? qsTr("La biblioteca está llena; borra una escena") : qsTr("Escribe un nombre y pulsa Intro")
            placeholderText: qsTr("Trabajo")
            disabled: DesktopScenes.full || !DesktopScenes.writable
            value: ""
            onCommitted: label => {
                const id = DesktopScenes.save(label);
                if (id)
                    root.openId = id;
                root.message = id ? "" : DesktopScenes.error;
            }
        }
        SettingActionRow {
            objectName: "sceneSettle"
            visible: DesktopScenes.unsaved !== null
            title: DesktopScenes.unsaved?.kind === "undo" && !DesktopScenes.unsaved.undo ? qsTr("Deshecha en pantalla · guardado pendiente") : qsTr("Aplicada en pantalla · guardado pendiente")
            detail: qsTr("El escritorio está bien. Falta anotarlo en la biblioteca; se hará al volver a poder escribirla")
            detailMaxLines: 3
            actionLabel: qsTr("Guardar otra vez")
            actionDisabled: DesktopScenes.busy || !DesktopScenes.writable
            onActivated: DesktopScenes.settle()
        }
        SettingActionRow {
            objectName: "sceneForgetStuck"
            visible: DesktopScenes.stuck !== ""
            title: DesktopScenes.stuck === "future" ? qsTr("Una versión más nueva dejó un cambio de escena a medias") : qsTr("El aviso de un cambio a medias está dañado")
            detail: qsTr("No se aplican escenas hasta que decidas. Tu escritorio está como lo ves; olvidarlo no lo cambia")
            detailMaxLines: 3
            actionLabel: qsTr("Olvidarlo")
            confirm: true
            onActivated: DesktopScenes.forgetStuck()
        }
        SettingActionRow {
            objectName: "sceneGiveBack"
            visible: DesktopScenes.recovery !== null
            title: qsTr("«%1» quedó a medias").arg(DesktopScenes.recovery?.label ?? "")
            detail: qsTr("Cortetsu se cerró mientras se guardaba y algo cambió después. Volver atrás solo toca lo que puso la escena")
            detailMaxLines: 3
            actionLabel: qsTr("Volver atrás")
            actionIcon: "undo"
            actionDisabled: DesktopScenes.busy
            onActivated: DesktopScenes.giveBack()
        }
        SettingActionRow {
            objectName: "sceneKeepCurrent"
            visible: DesktopScenes.recovery !== null
            title: qsTr("Dejar el escritorio como está ahora")
            actionLabel: qsTr("Dejarlo así")
            actionIcon: "check"
            actionDisabled: DesktopScenes.busy
            onActivated: DesktopScenes.keepCurrent()
        }
        SettingActionRow {
            objectName: "sceneUndo"
            visible: DesktopScenes.lastApplied !== null && !DesktopScenes.previewing
            actionDisabled: !DesktopScenes.canUndo
            title: qsTr("Se aplicó «%1»").arg(DesktopScenes.lastApplied?.label ?? "")
            detail: qsTr("Volver al escritorio de antes. Lo que hayas movido después se queda")
            actionLabel: qsTr("Deshacer")
            actionIcon: "undo"
            onActivated: DesktopScenes.undo()
        }
        SettingActionRow {
            objectName: "sceneOffer"
            visible: DesktopScenes.offer !== null
            title: (DesktopScenes.offer?.roles.length > 0 ? qsTr("Volvió una pantalla de «%1»") : qsTr("«%1» está lista para colocar")).arg(DesktopScenes.offer?.label ?? "")
            detail: qsTr("Su distribución sigue guardada")
            actionLabel: qsTr("Ver y colocar")
            actionIcon: "desktop_windows"
            onActivated: root.tryScene(DesktopScenes.offer.id)
        }
        SettingValueRow {
            visible: DesktopScenes.state === "ok" && !!(root.message || DesktopScenes.error)
            title: root.message || DesktopScenes.error
            value: ""
        }
        SettingValueRow {
            visible: DesktopScenes.state === "ok" && DesktopScenes.scenes.length === 0
            title: qsTr("Todavía no hay escenas")
            detail: qsTr("Coloca tus widgets y guárdalos aquí con un nombre")
            value: ""
        }
        Repeater {
            model: ScriptModel { values: DesktopScenes.scenes.map(scene => scene.id) }
            delegate: SettingActionRow {
                required property string modelData
                readonly property var scene: DesktopScenes.find(modelData)
                objectName: `scene-${modelData}`
                leadingIcon: "space_dashboard"
                title: scene?.label ?? ""
                detail: (scene?.outputs ?? []).map(output => qsTr("%1: %2").arg(DesktopScenes.roleLabel(output.role)).arg(output.widgets.length === 1 ? qsTr("1 widget") : qsTr("%1 widgets").arg(output.widgets.length))).join(" · ")
                actionLabel: qsTr("Probar")
                actionIcon: "visibility"
                onActivated: root.tryScene(modelData)
                interactive: true
                onClicked: { root.openId = root.openId === modelData ? "" : modelData; root.againstId = ""; }
            }
        }
    }

    SettingsGroup {
        id: details
        readonly property var plan: root.openScene ? DesktopScenes.makePlan(root.openScene) : null
        visible: root.openScene !== null
        title: root.openScene?.label ?? ""
        icon: "tune"
        detail: qsTr("Lo que cambiaría ahora mismo. Contorno: dónde está cada widget; relleno: dónde quedaría")

        SceneMap {
            Layout.fillWidth: true
            Layout.margins: CortetsuDesign.spacingStandard
            plan: details.plan
        }
        Repeater {
            model: details.plan ? DesktopScenes.describeOutputs(details.plan) : []
            delegate: SettingValueRow {
                required property var modelData
                title: modelData.title
                detail: modelData.lines.join("\n")
                detailMaxLines: 12
                value: modelData.changes > 0 ? modelData.changes === 1 ? qsTr("1 cambio") : qsTr("%1 cambios").arg(modelData.changes) : ""
            }
        }
        SettingTextRow {
            objectName: "sceneRename"
            title: qsTr("Nombre")
            value: root.openScene?.label ?? ""
            onCommitted: label => DesktopScenes.rename(root.openId, label)
        }
        SettingTextRow {
            objectName: "sceneProject"
            title: qsTr("Proponerla con un proyecto")
            detail: qsTr("La carpeta que abres con >proy. Queda en este equipo y no se exporta")
            placeholderText: "~/proyecto"
            fieldWidth: Math.min(420, width * 0.55)
            value: Paths.shortenHome(DesktopScenes.projectOf(root.openId))
            onCommitted: path => root.message = DesktopScenes.bindProject(root.openId, path ? Paths.absolutePath(path) : "") ? "" : DesktopScenes.error
        }
        SettingSelectRow {
            objectName: "sceneWallpapers"
            readonly property string chosen: DesktopScenes.listOf(root.openId) ?? "keep"
            visible: CortetsuWallpapers.listOptions.length > 1 || chosen !== "keep"
            presentation: "dropdown"
            title: qsTr("Fondos de esta escena")
            detail: CortetsuWallpapers.rotation.enabled ? qsTr("La rotación pasa a esta lista al aplicar la escena") : qsTr("Hace falta «Cambiar el fondo solo», en Fondo")
            options: [{ value: "keep", label: qsTr("Los que haya") }].concat(CortetsuWallpapers.listOptions.map(id => ({ value: id, label: CortetsuWallpapers.listLabel(id) })))
            current: chosen
            onChosen: value => DesktopScenes.setList(root.openId, value === "keep" ? null : value)
        }
        SettingActionRow {
            objectName: "sceneOverwrite"
            title: qsTr("Guardar encima el escritorio de ahora")
            detail: qsTr("Las pantallas que no están conectadas conservan lo suyo")
            actionLabel: qsTr("Guardar")
            actionIcon: "save"
            confirm: true
            onActivated: DesktopScenes.save("", root.openId)
        }
        SettingActionRow {
            objectName: "sceneDuplicate"
            title: qsTr("Duplicar")
            actionLabel: qsTr("Duplicar")
            actionIcon: "content_copy"
            actionDisabled: DesktopScenes.full
            onActivated: root.openId = DesktopScenes.duplicate(root.openId) || root.openId
        }
        SettingSelectRow {
            objectName: "sceneCompare"
            visible: DesktopScenes.scenes.length > 1
            presentation: "dropdown"
            title: qsTr("Comparar con")
            options: [{ value: "", label: qsTr("Ninguna"), name: "scene-against-none" }].concat(DesktopScenes.scenes.filter(scene => scene.id !== root.openId).map(scene => ({ value: scene.id, label: scene.label, name: `scene-against-${scene.id}` })))
            current: root.againstId
            onChosen: value => root.againstId = value
        }
        Repeater {
            model: root.openScene && DesktopScenes.find(root.againstId) ? root.differences(root.openScene, DesktopScenes.find(root.againstId)) : []
            delegate: SettingValueRow {
                required property string modelData
                title: modelData
                value: ""
            }
        }
        SettingActionRow {
            objectName: "sceneExport"
            title: qsTr("Exportar a un archivo")
            detail: exported.path ? qsTr("Se guarda en %1. Sin textos, rutas ni datos de tus pantallas").arg(Paths.shortenHome(exported.path)) : ""
            actionLabel: qsTr("Exportar")
            actionIcon: "save"
            onActivated: exported.setText(DesktopScenes.exportText(root.openId))
        }
        SettingActionRow {
            objectName: "sceneRemove"
            title: qsTr("Borrar esta escena")
            detail: qsTr("El escritorio no cambia")
            actionLabel: qsTr("Borrar")
            actionIcon: "delete"
            danger: true
            confirm: true
            onActivated: { const id = root.openId; root.openId = ""; DesktopScenes.remove(id); }
        }
    }

    SettingsGroup {
        title: qsTr("Traer una escena")
        icon: "file_open"
        detail: qsTr("Se comprueba entera antes de añadirla, y no cambia el escritorio hasta que la pruebes")

        SettingTextRow {
            objectName: "sceneImport"
            title: qsTr("Archivo")
            detail: qsTr("La ruta de un archivo exportado desde Cortetsu")
            placeholderText: "~/escena.json"
            fieldWidth: Math.min(420, width * 0.55)
            value: ""
            onCommitted: path => { DesktopScenes.dropImport(); imported.path = ""; imported.path = Paths.absolutePath(path); }
        }
        Repeater {
            model: DesktopScenes.incoming ? DesktopScenes.describeImport() : []
            delegate: SettingValueRow {
                required property var modelData
                title: modelData.title
                detail: modelData.lines.join("\n")
                detailMaxLines: 12
                value: ""
            }
        }
        SettingActionRow {
            objectName: "sceneImportAccept"
            visible: DesktopScenes.incoming !== null
            title: qsTr("Añadirla a tus escenas")
            detail: qsTr("El escritorio no cambia y ningún contexto la usa hasta que la elijas")
            actionLabel: qsTr("Añadir")
            actionIcon: "add"
            actionDisabled: DesktopScenes.full || !DesktopScenes.writable
            onActivated: {
                const id = DesktopScenes.acceptImport();
                root.message = id ? "" : DesktopScenes.error;
                if (id)
                    root.openId = id;
            }
        }
        SettingActionRow {
            objectName: "sceneImportDrop"
            visible: DesktopScenes.incoming !== null
            title: qsTr("No añadirla")
            actionLabel: qsTr("Descartar")
            actionIcon: "close"
            onActivated: DesktopScenes.dropImport()
        }
    }

    FileView {
        id: exported
        path: root.openScene ? `${Paths.home}/${root.slug(root.openScene.label)}.escena.json` : ""
        preload: false
        printErrors: false
        atomicWrites: true
        onSaved: root.message = qsTr("Escena exportada en %1").arg(Paths.shortenHome(path))
        onSaveFailed: root.message = qsTr("No se pudo escribir %1").arg(Paths.shortenHome(path))
    }
    FileView {
        id: imported
        printErrors: false
        onLoaded: {
            root.message = DesktopScenes.readImport(text()) ? "" : DesktopScenes.error;
        }
        onLoadFailed: if (path) root.message = qsTr("No se pudo leer %1").arg(Paths.shortenHome(path))
    }
}
