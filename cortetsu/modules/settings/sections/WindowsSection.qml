pragma ComponentBehavior: Bound

import QtQuick
import QtQuick.Layouts
import "../../../components"
import "../../../theme"
import "../.."
import ".."
import "../controls"
import "../../WindowStyle.js" as WindowStyle

// How Hyprland draws application windows. Each change is written to
// preferences.json and HyprWindowStyle asks Hyprland to reread its config;
// the status line says whether it did.
SettingsFlow {
    id: root
    required property var context

    readonly property var overrides: CortetsuConfig.windows
    function value(key: string): var {
        return WindowStyle.value(root.overrides, key);
    }
    function set(key: string, next: var): void {
        CortetsuConfig.setWindowStyle(key, next);
    }

    SettingsGroup {
        layoutMode: "boxed"
        title: qsTr("Espacio y bordes")
        icon: "space_dashboard"
        detail: qsTr("Hyprland lo aplica a todas las ventanas al momento")

        WindowLevelRow { key: "gapsIn"; title: qsTr("Separación entre ventanas") }
        WindowLevelRow { key: "gapsOut"; title: qsTr("Margen hasta el borde de la pantalla") }
        WindowLevelRow { key: "gapsWorkspaces"; title: qsTr("Separación al cambiar de escritorio") }
        WindowLevelRow { key: "borderSize"; title: qsTr("Grosor del borde") }
        WindowLevelRow { key: "rounding"; title: qsTr("Radio de las esquinas") }
    }

    SettingsGroup {
        layoutMode: "boxed"
        title: qsTr("Material")

        WindowLevelRow { key: "opacity"; percent: true; title: qsTr("Opacidad de las ventanas") }

        SettingToggleRow {
            objectName: "window-shadowEnabled"
            title: qsTr("Sombra")
            checked: root.value("shadowEnabled")
            defaultValue: WindowStyle.DEFAULTS.shadowEnabled
            onToggled: value => root.set("shadowEnabled", value)
        }
    }

    SettingsGroup {
        objectName: "windowBlur"
        layoutMode: "expander"
        title: qsTr("Desenfoque")
        icon: "blur_on"
        detail: qsTr("Solo se ve con una opacidad menor que 100 %")
        headerControls: CortetsuToggle {
            objectName: "windowBlurSwitch"
            accessibleName: qsTr("Desenfoque detrás de las ventanas")
            checked: root.value("blurEnabled")
            onToggled: value => root.set("blurEnabled", value)
        }

        SettingToggleRow {
            objectName: "window-blurEnabled"
            title: qsTr("Desenfoque detrás de las ventanas")
            detail: qsTr("Solo se ve con una opacidad menor que 100 %")
            checked: root.value("blurEnabled")
            defaultValue: WindowStyle.DEFAULTS.blurEnabled
            onToggled: value => root.set("blurEnabled", value)
        }
        WindowLevelRow { key: "blurSize"; title: qsTr("Intensidad del desenfoque"); disabled: !root.value("blurEnabled") }
        WindowLevelRow {
            key: "blurPasses"
            plain: true
            title: qsTr("Pasadas del desenfoque")
            disabled: !root.value("blurEnabled")
        }
    }

    PrivateAppsGroup {}

    SettingsGroup {
        title: qsTr("Animaciones de ventanas")
        icon: "animation"

        SettingToggleRow {
            objectName: "window-animationsEnabled"
            title: qsTr("Animar ventanas y escritorios")
            detail: CortetsuConfig.reducedMotion
                ? qsTr("Desactivadas mientras «Reducir movimiento» esté activo")
                : qsTr("Su duración sigue la de Accesibilidad › Movimiento")
            disabled: CortetsuConfig.reducedMotion
            checked: root.value("animationsEnabled") && !CortetsuConfig.reducedMotion
            defaultValue: WindowStyle.DEFAULTS.animationsEnabled
            onToggled: value => root.set("animationsEnabled", value)
        }

        SettingActionRow {
            objectName: "window-reset"
            title: qsTr("Restablecer el aspecto de las ventanas")
            detail: Object.keys(root.overrides).length === 0
                ? qsTr("Ya se usa el aspecto de Cortetsu")
                : qsTr("%n ajuste(s) cambiado(s) vuelven al valor de Cortetsu", "", Object.keys(root.overrides).length)
            actionLabel: qsTr("Restablecer")
            actionIcon: "restart_alt"
            actionDisabled: Object.keys(root.overrides).length === 0
            confirm: true
            onActivated: CortetsuConfig.resetWindowStyle()
        }
    }
}
