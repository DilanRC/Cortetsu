pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../components"
import "../../../theme"
import "../.."
import "../controls"
import "../../ScreenPrefs.js" as ScreenPrefs
import "../../SurfaceRegistry.js" as SurfaceRegistry
import "../../OverviewStyle.js" as OverviewStyle
import "../../HubAnchor.js" as HubAnchor

// Per-screen exceptions to the general settings. A setting without an
// exception follows the general value, and changes when it changes. Screens
// are recognised by model and serial number: plugged back in, on any port,
// they find their exceptions again.
SettingsFlow {
    id: root
    objectName: "screensSection"
    required property var context

    // The screens plugged in now (a test may hand in its own).
    property var connected: CortetsuScreens.screens
    readonly property var connectedKeys: connected.map(screen => ScreenPrefs.keyFor(screen))
    // Remembered screens that are not plugged in now.
    readonly property var absentKeys: Object.keys(CortetsuConfig.screens).filter(key => !connectedKeys.includes(key))
    property string selectedKey: ""
    readonly property string currentKey: connectedKeys.includes(selectedKey) || absentKeys.includes(selectedKey)
        ? selectedKey : (connectedKeys[0] ?? "")
    readonly property var screen: connected[connectedKeys.indexOf(currentKey)] ?? null
    readonly property var entry: CortetsuConfig.screens[currentKey] ?? null
    readonly property int exceptionCount: Object.keys(entry?.overrides ?? {}).length

    readonly property var hubParts: ({ mode: qsTr("Modo y espacios"), apps: qsTr("Aplicaciones"), tray: qsTr("Bandeja"), status: qsTr("Estado"), media: qsTr("Lo que suena") })

    function own(path: string): var {
        return entry?.overrides?.[path];
    }
    function shown(path: string): var {
        const value = root.own(path);
        return value !== undefined ? value : CortetsuConfig.globalValue(path);
    }
    function set(path: string, value: var): void {
        if (root.screen)
            CortetsuConfig.setScreenOverride(root.screen, path, value);
    }
    function inherit(path: string): void {
        CortetsuConfig.clearScreenOverride(root.currentKey, path);
    }
    function describe(path: string, value: var): string {
        const labels = {
            compact: qsTr("Compactas"), standard: qsTr("Normales"), large: qsTr("Grandes"),
            live: qsTr("En vivo"), snapshot: qsTr("Captura al abrir"), icon: qsTr("Solo icono"),
            all: qsTr("Todas"), monitor: qsTr("Las de esta pantalla"), workspace: qsTr("Las del escritorio activo"),
            airy: qsTr("Amplia")
        };
        if (path === "bottomHub.offset") return qsTr("%1 px").arg(value);
        if (path === "bottomHub.position") return value < 0 ? qsTr("En la esquina") : qsTr("%1 % del borde").arg(Math.round(value * 100));
        if (path === "bottomHub.spacing" && value === "compact") return qsTr("Compacta");
        if (path === "bottomHub.spacing" && value === "standard") return qsTr("Normal");
        if (path === "bottomHub.order") return value.split(",").map(group => ({ core: qsTr("Núcleo"), apps: qsTr("Apps"), system: qsTr("Sistema") })[group]).join(" · ");
        if (path === "bottomHub.hidden") return value === "" ? qsTr("Ninguna") : value.split(",").map(part => root.hubParts[part]).join(", ");
        if (path === "hub.density") return value === "compact" ? qsTr("Compacta") : qsTr("Normal");
        if (path === "hub.shape") return value === "band" ? qsTr("Clásica") : qsTr("Islas");
        if (path === "osd.position")
            return ({ top: qsTr("Arriba"), bottom: qsTr("Abajo") })[value] ?? HubAnchor.labels[value] ?? String(value);
        if (path === "notifications.popups") return value ? qsTr("Se muestran") : qsTr("Solo en el historial");
        if (path === "transparencyEnabled") return value ? qsTr("Translúcidas") : qsTr("Opacas");
        if (path === "wallpaper.list") return CortetsuWallpapers.listLabel(value);
        return labels[value] ?? String(value);
    }
    function titleOf(path: string): string {
        return ({
            "overview.maxColumns": qsTr("Columnas del Overview"), "overview.cardSize": qsTr("Tamaño de las tarjetas"),
            "overview.scope": qsTr("Ventanas que lista el Overview"), "overview.previews": qsTr("Vista previa del Overview"),
            "bottomHub.spacing": qsTr("Separación entre islas del Hub"),
            "bottomHub.anchor": qsTr("Posición del Hub"), "bottomHub.offset": qsTr("Distancia del Hub a la esquina"),
            "bottomHub.position": qsTr("Punto del Hub en el borde"), "bottomHub.order": qsTr("Orden de las islas"), "bottomHub.hidden": qsTr("Partes ocultas del Hub"), "hub.density": qsTr("Densidad del Hub"), "hub.shape": qsTr("Forma del Hub"), workspacesShown: qsTr("Espacios visibles"),
            "osd.position": qsTr("Indicador de volumen y brillo"), "notifications.popups": qsTr("Avisos emergentes"),
            "transparencyEnabled": qsTr("Superficies"), "wallpaper.list": qsTr("Lista de fondos")
        })[path] ?? path;
    }
    function rowDetail(path: string): string {
        return root.own(path) !== undefined
            ? qsTr("Propio de esta pantalla · general: %1").arg(root.describe(path, CortetsuConfig.globalValue(path)))
            : qsTr("Sigue el valor general");
    }
    function inheritHint(path: string): string {
        return qsTr("Seguir el valor general (%1)").arg(root.describe(path, CortetsuConfig.globalValue(path)));
    }

    SettingsGroup {
        title: qsTr("Pantalla")
        icon: "monitor"
        detail: qsTr("Se reconoce por modelo y número de serie: al reconectarla, en cualquier puerto, recupera sus excepciones")

        SettingSelectRow {
            objectName: "screenPicker"
            presentation: "dropdown"
            title: qsTr("Pantalla que se configura")
            options: root.connected.map((screen, i) => ({
                value: root.connectedKeys[i],
                label: screen.model ? `${screen.name} · ${screen.model}` : (screen.name || qsTr("Pantalla %1").arg(i + 1)),
                icon: "monitor",
                name: `screen-${screen.name}`
            })).concat(root.absentKeys.map(key => ({
                value: key,
                label: qsTr("%1 (desconectada)").arg(CortetsuConfig.screens[key].label || key),
                icon: "desktop_access_disabled",
                name: `screen-absent-${key}`
            })))
            current: root.currentKey
            onChosen: value => root.selectedKey = value
        }
    }

    SettingsGroup {
        visible: root.screen !== null
        title: qsTr("Overview en esta pantalla")
        icon: "grid_view"
        detail: root.exceptionCount === 0
            ? qsTr("Sin excepciones: usa los valores generales de Escritorio › Lanzador y Overview y de Hub y paneles")
            : qsTr("%n ajuste(s) propio(s); el botón de cada uno vuelve al valor general", "", root.exceptionCount)

        SettingSliderRow {
            objectName: "screen-overview.maxColumns"
            title: qsTr("Columnas como máximo")
            from: OverviewStyle.LIMITS.maxColumns[0]
            to: OverviewStyle.LIMITS.maxColumns[1]
            step: 1
            value: root.shown("overview.maxColumns")
            valueText: root.own("overview.maxColumns") !== undefined ? String(Math.round(value)) : qsTr("%1 · general").arg(Math.round(value))
            overridden: root.own("overview.maxColumns") !== undefined
            resetHint: root.inheritHint("overview.maxColumns")
            resetAction: () => root.inherit("overview.maxColumns")
            onMoved: next => root.set("overview.maxColumns", Math.round(next))
        }

        Repeater {
            model: [
                { path: "overview.cardSize", title: qsTr("Tamaño de las tarjetas"), values: OverviewStyle.CHOICES.cardSize },
                { path: "overview.scope", title: qsTr("Ventanas que lista"), values: OverviewStyle.CHOICES.scope },
                { path: "overview.previews", title: qsTr("Vista previa"), values: OverviewStyle.CHOICES.previews }
            ]
            SettingSelectRow {
                required property var modelData
                objectName: "screen-" + modelData.path
                title: modelData.title
                detail: root.rowDetail(modelData.path)
                options: modelData.values.map(value => ({ value, label: root.describe(modelData.path, value), name: `screen-${modelData.path}-${value}` }))
                current: root.shown(modelData.path)
                overridden: root.own(modelData.path) !== undefined
                resetHint: root.inheritHint(modelData.path)
                resetAction: () => root.inherit(modelData.path)
                onChosen: value => root.set(modelData.path, value)
            }
        }
    }

    SettingsGroup {
        visible: root.screen !== null
        title: qsTr("Hub en esta pantalla")
        icon: "dock_to_bottom"

        Repeater {
            model: [
                { path: "hub.density", title: qsTr("Densidad propia del Hub"), values: SurfaceRegistry.variantsOf(ScreenPrefs.HUB_VARIANTS["hub.density"]) },
                { path: "hub.shape", title: qsTr("Forma propia del Hub"), values: SurfaceRegistry.variantsOf(ScreenPrefs.HUB_VARIANTS["hub.shape"]) },
                { path: "bottomHub.spacing", title: qsTr("Separación entre islas"), values: ScreenPrefs.HUB_SPACING },
                { path: "bottomHub.order", title: qsTr("Orden de las islas"),
                    values: ["core,apps,system", "core,system,apps", "apps,core,system", "apps,system,core", "system,core,apps", "system,apps,core"] }
            ]
            SettingSelectRow {
                required property var modelData
                objectName: "screen-" + modelData.path
                title: modelData.title
                detail: root.rowDetail(modelData.path)
                options: modelData.values.map(value => ({ value, label: root.describe(modelData.path, value), name: `screen-${modelData.path}-${value}` }))
                current: root.shown(modelData.path)
                overridden: root.own(modelData.path) !== undefined
                resetHint: root.inheritHint(modelData.path)
                resetAction: () => root.inherit(modelData.path)
                onChosen: value => root.set(modelData.path, value)
            }
        }

        // What this screen's Hub would look like, with sample data.
        Item {
            Layout.fillWidth: true
            implicitHeight: sample.height * sample.scale
            clip: true
            HubSample {
                id: sample
                objectName: "screenHubSample"
                readonly property var hidden: String(root.shown("bottomHub.hidden")).split(",")
                anchors.top: parent.top
                anchors.horizontalCenter: parent.horizontalCenter
                transformOrigin: Item.Top
                scale: Math.min(1, parent.width / width)
                enabled: false
                order: String(root.shown("bottomHub.order")).split(",")
                banded: root.shown("hub.shape") === "band"
                compact: root.shown("hub.density") === "compact"
                modeVisible: !hidden.includes("mode"); appsVisible: !hidden.includes("apps"); trayVisible: !hidden.includes("tray"); statusVisible: !hidden.includes("status")
                mediaTrack: hidden.includes("media") ? null : ({ title: qsTr("Canción"), artist: qsTr("Artista"), art: "", playing: true })
            }
        }
        Repeater {
            model: ScreenPrefs.HUB_PARTS
            SettingToggleRow {
                required property string modelData
                readonly property var hidden: root.shown("bottomHub.hidden").split(",").filter(Boolean)
                objectName: "screen-hub-part-" + modelData
                title: root.hubParts[modelData]
                // «Modo» and «Estado» are the ways back to Settings: one stays.
                readonly property string other: modelData === "mode" ? "status" : modelData === "status" ? "mode" : ""
                disabled: other !== "" && hidden.includes(other) && !hidden.includes(modelData)
                detail: disabled ? qsTr("Se queda: es la entrada a Ajustes en esta pantalla") : root.own("bottomHub.hidden") !== undefined ? qsTr("Propio de esta pantalla") : qsTr("Sigue el valor general")
                checked: !hidden.includes(modelData)
                onToggled: value => root.set("bottomHub.hidden", (value ? hidden.filter(part => part !== modelData) : hidden.concat([modelData])).join(","))
            }
        }

        SettingSliderRow {
            objectName: "screen-workspacesShown"
            title: qsTr("Espacios visibles")
            from: 1
            to: 10
            step: 1
            value: root.shown("workspacesShown")
            valueText: root.own("workspacesShown") !== undefined ? String(Math.round(value)) : qsTr("%1 · general").arg(Math.round(value))
            overridden: root.own("workspacesShown") !== undefined
            resetHint: root.inheritHint("workspacesShown")
            resetAction: () => root.inherit("workspacesShown")
            onMoved: next => root.set("workspacesShown", Math.round(next))
        }
    }

    SettingsGroup {
        visible: root.screen !== null
        title: qsTr("Avisos y superficies en esta pantalla")
        icon: "notifications"

        Repeater {
            model: [
                // The corners place the «Mínima» pill; the capsule keeps to
                // the centre of that edge and the floating slab to the right.
                { path: "osd.position", title: qsTr("Indicador de volumen y brillo"), values: ScreenPrefs.OSD_POSITIONS,
                    note: qsTr("Las esquinas son para la «Mínima»; la «Flotante» va siempre a la derecha") },
                { path: "notifications.popups", title: qsTr("Avisos emergentes"), values: [true, false] },
                { path: "transparencyEnabled", title: qsTr("Superficies"), values: [false, true] }
            ]
            SettingSelectRow {
                required property var modelData
                objectName: "screen-" + modelData.path
                title: modelData.title
                detail: modelData.note ? `${root.rowDetail(modelData.path)}. ${modelData.note}` : root.rowDetail(modelData.path)
                options: modelData.values.map(value => ({ value, label: root.describe(modelData.path, value), name: `screen-${modelData.path}-${value}` }))
                current: root.shown(modelData.path)
                overridden: root.own(modelData.path) !== undefined
                resetHint: root.inheritHint(modelData.path)
                resetAction: () => root.inherit(modelData.path)
                onChosen: value => root.set(modelData.path, value)
            }
        }
    }

    SettingsGroup {
        visible: root.screen !== null && (CortetsuWallpapers.listOptions.length > 1 || root.own("wallpaper.list") !== undefined)
        title: qsTr("Fondo en esta pantalla")
        icon: "wallpaper"

        SettingSelectRow {
            objectName: "screen-wallpaper.list"
            readonly property bool gone: !CortetsuWallpapers.listOptions.includes(current)
            presentation: "dropdown"
            title: qsTr("De dónde salen")
            detail: !CortetsuWallpapers.rotation.enabled ? qsTr("Se usa con la rotación encendida; ahora sigue el fondo general")
                : gone ? qsTr("«%1» ya no existe; sigue el fondo general").arg(CortetsuWallpapers.listLabel(current))
                : root.rowDetail("wallpaper.list")
            options: CortetsuWallpapers.listOptions.map(value => ({ value, label: CortetsuWallpapers.listLabel(value) }))
            current: root.shown("wallpaper.list")
            overridden: root.own("wallpaper.list") !== undefined
            resetHint: root.inheritHint("wallpaper.list")
            resetAction: () => root.inherit("wallpaper.list")
            onChosen: value => root.set("wallpaper.list", value)
        }
    }

    SettingsGroup {
        visible: root.screen === null && root.entry !== null
        title: qsTr("Excepciones guardadas")
        icon: "desktop_access_disabled"
        detail: qsTr("Esta pantalla no está conectada; sus excepciones vuelven a aplicarse al conectarla")

        Repeater {
            model: Object.keys(root.entry?.overrides ?? {})
            SettingValueRow {
                required property string modelData
                title: root.titleOf(modelData)
                value: root.describe(modelData, root.entry?.overrides?.[modelData])
            }
        }
    }

    SettingsGroup {
        visible: root.entry !== null
        title: qsTr("Olvidar")
        icon: "delete_sweep"

        SettingActionRow {
            objectName: "screen-forget"
            title: qsTr("Quitar todas las excepciones de esta pantalla")
            detail: qsTr("Vuelve a usar los valores generales en todo")
            actionLabel: qsTr("Quitar")
            actionIcon: "restart_alt"
            danger: true
            confirm: true
            onActivated: {
                CortetsuConfig.forgetScreen(root.currentKey);
                root.selectedKey = "";
            }
        }
    }
}
