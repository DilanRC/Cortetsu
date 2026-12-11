pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../theme"
import "../.."
import ".."
import "../controls"
import "../../OverviewStyle.js" as OverviewStyle

// The Overview (SUPER+Tab). Every choice changes what the next opening
// shows; the four marked "por pantalla" can differ on each monitor in
// Sistema › Ajustes por pantalla.
ColumnLayout {
    id: root
    required property var context
    spacing: CortetsuDesign.spacingSection

    readonly property var overrides: CortetsuConfig.overview
    function value(key: string): var {
        return OverviewStyle.value(root.overrides, key);
    }
    function set(key: string, next: var): void {
        CortetsuConfig.setOverview(key, next);
    }
    // How many screens have their own value for `key`.
    function screenExceptions(key: string): int {
        const screens = CortetsuConfig.screens;
        return Object.keys(screens).filter(id => screens[id].overrides?.[`overview.${key}`] !== undefined).length;
    }
    function scopedDetail(key: string, text: string): string {
        const n = root.screenExceptions(key);
        return n > 0 ? qsTr("%1 · %n pantalla(s) con valor propio", "", n).arg(text) : text;
    }

    SettingsGroup {
        title: qsTr("Distribución")
        icon: "grid_view"

        SettingSliderRow {
            objectName: "overview-maxColumns"
            title: qsTr("Columnas como máximo")
            from: OverviewStyle.LIMITS.maxColumns[0]
            to: OverviewStyle.LIMITS.maxColumns[1]
            step: 1
            value: root.value("maxColumns")
            defaultValue: OverviewStyle.DEFAULTS.maxColumns
            valueText: String(Math.round(value))
            onMoved: next => root.set("maxColumns", Math.round(next))
        }

        SettingChoiceChips {
            objectName: "overview-cardSize"
            title: qsTr("Tamaño de las tarjetas")
            detail: root.scopedDetail("cardSize", qsTr("El ancho máximo de cada ventana; con muchas ventanas manda el espacio"))
            options: [
                { value: "compact", label: qsTr("Compactas"), name: "overviewCard-compact" },
                { value: "standard", label: qsTr("Normales"), name: "overviewCard-standard" },
                { value: "large", label: qsTr("Grandes"), name: "overviewCard-large" }
            ]
            current: root.value("cardSize")
            defaultValue: OverviewStyle.DEFAULTS.cardSize
            onChosen: value => root.set("cardSize", value)
        }

        SettingSliderRow {
            objectName: "overview-cardGap"
            title: qsTr("Separación entre tarjetas")
            from: OverviewStyle.LIMITS.cardGap[0]
            to: OverviewStyle.LIMITS.cardGap[1]
            step: OverviewStyle.LIMITS.cardGap[2]
            value: root.value("cardGap")
            defaultValue: OverviewStyle.DEFAULTS.cardGap
            valueText: qsTr("%1 px").arg(Math.round(value))
            onMoved: next => root.set("cardGap", next)
        }
    }

    SettingsGroup {
        title: qsTr("Qué muestra")
        icon: "filter_list"

        SettingChoiceChips {
            objectName: "overview-scope"
            title: qsTr("Ventanas")
            detail: root.scopedDetail("scope", qsTr("En cada pantalla, el Overview lista estas ventanas"))
            options: [
                { value: "all", label: qsTr("Todas"), icon: "select_all", name: "overviewScope-all" },
                { value: "monitor", label: qsTr("Las de esta pantalla"), icon: "monitor", name: "overviewScope-monitor" },
                { value: "workspace", label: qsTr("Las del escritorio activo"), icon: "space_dashboard", name: "overviewScope-workspace" }
            ]
            current: root.value("scope")
            defaultValue: OverviewStyle.DEFAULTS.scope
            onChosen: value => root.set("scope", value)
        }

        SettingChoiceChips {
            objectName: "overview-sort"
            title: qsTr("Orden")
            options: [
                { value: "workspace", label: qsTr("Por escritorio"), name: "overviewSort-workspace" },
                { value: "recent", label: qsTr("Uso reciente"), name: "overviewSort-recent" },
                { value: "title", label: qsTr("Por título"), name: "overviewSort-title" }
            ]
            current: root.value("sort")
            defaultValue: OverviewStyle.DEFAULTS.sort
            onChosen: value => root.set("sort", value)
        }
    }

    SettingsGroup {
        title: qsTr("Vistas previas y movimiento")
        icon: "preview"

        SettingChoiceChips {
            objectName: "overview-previews"
            title: qsTr("Vista previa de cada ventana")
            detail: root.scopedDetail("previews", root.value("previews") === "live"
                ? qsTr("Se actualiza mientras el Overview está abierto; usa más GPU")
                : root.value("previews") === "icon"
                    ? qsTr("Solo el icono de la aplicación; no captura las ventanas")
                    : qsTr("Una captura al abrir el Overview"))
            options: [
                { value: "snapshot", label: qsTr("Captura al abrir"), icon: "photo_camera", name: "overviewPreview-snapshot" },
                { value: "live", label: qsTr("En vivo"), icon: "videocam", name: "overviewPreview-live" },
                { value: "icon", label: qsTr("Solo icono"), icon: "apps", name: "overviewPreview-icon" }
            ]
            current: root.value("previews")
            defaultValue: OverviewStyle.DEFAULTS.previews
            onChosen: value => root.set("previews", value)
        }

        SettingToggleRow {
            objectName: "overview-hoverLift"
            title: qsTr("Realzar la tarjeta seleccionada")
            detail: CortetsuConfig.reducedMotion
                ? qsTr("Sin animación mientras «Reducir movimiento» esté activo")
                : qsTr("La aparición sigue la duración de Accesibilidad › Movimiento")
            checked: root.value("hoverLift")
            defaultValue: OverviewStyle.DEFAULTS.hoverLift
            onToggled: value => root.set("hoverLift", value)
        }

        SettingActionRow {
            objectName: "overview-reset"
            title: qsTr("Restablecer el Overview")
            detail: Object.keys(root.overrides).length === 0
                ? qsTr("Ya se usan los valores de Cortetsu")
                : qsTr("%n ajuste(s) cambiado(s) vuelven al valor de Cortetsu; las excepciones por pantalla se conservan", "", Object.keys(root.overrides).length)
            actionLabel: qsTr("Restablecer")
            actionIcon: "restart_alt"
            actionDisabled: Object.keys(root.overrides).length === 0
            confirm: true
            onActivated: CortetsuConfig.resetOverview()
        }
    }

    // Alt+Tab is the other way between windows; its look lives beside the
    // Overview's.
    SettingsGroup {
        title: qsTr("Alt+Tab")
        icon: "swap_horiz"

        SwitcherVariantPicker {}
    }
}
